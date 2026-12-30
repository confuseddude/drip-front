import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient, SocketException;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../repositories/auth_repository.dart';
import 'kept_answers.dart';

/// A failed API call. [status] is the HTTP status (0 for "never reached the
/// server"); [message] is the backend's `{ error }` text when there is one.
class ApiException implements Exception {
  const ApiException(
    this.status,
    this.message, {
    this.details = const [],
    this.retryAfter,
    this.code,
  });

  final int status;
  final String message;
  final List<String> details;

  /// From the `Retry-After` header on a 429.
  final Duration? retryAfter;

  /// The backend's machine-readable reason (`quota`, `no_photo`…), if any.
  final String? code;

  bool get isNetwork => status == 0;
  bool get isUnauthorized => status == 401;
  bool get isNotFound => status == 404;
  bool get isRateLimited => status == 429;

  /// Short, human copy for toasts and error states.
  String get friendly => switch (status) {
    0 => "Can't reach Drip. Check your connection.",
    401 => 'Your session ended. Sign in again.',
    429 => 'Slow down a little, try again in a moment.',
    >= 500 => 'Something went wrong on our side. Try again.',
    _ => message,
  };

  @override
  String toString() => 'ApiException($status): $message';
}

/// The one door to the Drip API (`docs/API.md` in Backend_app).
///
/// - Adds `Authorization: Bearer <jwt>` to every call except the health
///   check and `/meta`.
/// - On a 401 it refreshes the session once and retries; if that fails too,
///   it signs out (the router then returns to the welcome screen).
/// - On a 429 it waits out a short `Retry-After` once, else surfaces it.
/// - Errors come back as `{ "error": "...", "details"?: [...] }`.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required this._auth,
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
    this.uploadHeaders = const {},
    this.onFailure,
    this.kept,
    this.renewAfter = Duration.zero,
  }) : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
       _http =
           client ??
           // Held open between taps: a new connection costs three trips to
           // the server before the first word.
           IOClient(HttpClient()..idleTimeout = const Duration(seconds: 55));

  final Uri _base;
  final AuthRepository _auth;
  final http.Client _http;
  final Duration timeout;

  /// Extra headers for direct-to-storage uploads (the Supabase `apikey`).
  final Map<String, String> uploadHeaders;

  /// Told about every failed call (method, path, status; never the body),
  /// for the app's error reports.
  final void Function(String method, String path, int status)? onFailure;

  /// Last time's answers, shown while the new ones come. Null asks each time.
  final KeptAnswers? kept;

  /// How long the new one waits, so the screen just opened is drawn first.
  final Duration renewAfter;

  final _asked = <String>{};
  final _fresh = <String, String>{};
  final _changes = <String, int>{};
  final _renewed = StreamController<String>.broadcast();

  /// The path of each answer that turned out different from the one shown in
  /// its place. Ask for it again: the new one is here already.
  Stream<String> get renewed => _renewed.stream;

  // `/health` on Cloud Run, which keeps `/healthz` for itself on `*.run.app`.
  static const _publicPaths = {'/health', '/healthz', '/meta'};

  /// Longest `Retry-After` worth waiting for silently before giving up.
  static const _maxSilentWait = Duration(seconds: 4);

  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final who = _publicPaths.contains(path) ? 'all' : _who(_auth.accessToken);
    if (kept == null || who == null || !KeptAnswers.keeps(path, query)) {
      return _call('GET', path, query: query);
    }
    final key = KeptAnswers.key(who, path, query);
    final fresh = _fresh.remove(key);
    if (fresh != null) return jsonDecode(fresh);
    // Only the first time it's asked for: after that someone pulled to
    // refresh, or changed something, and wants to know how it is now.
    if (_asked.add(key)) {
      final last = kept!.read(key);
      if (last != null) {
        unawaited(_renew(path, query, key, last));
        return jsonDecode(last);
      }
    }
    final before = _changes[path];
    final answer = await _call('GET', path, query: query);
    if (_changes[path] == before) kept!.put(key, jsonEncode(answer));
    return answer;
  }

  Future<void> _renew(
    String path,
    Map<String, String>? query,
    String key,
    String last,
  ) async {
    if (renewAfter > Duration.zero) await Future<void>.delayed(renewAfter);
    final before = _changes[path];
    try {
      final body = jsonEncode(await _call('GET', path, query: query));
      if (_changes[path] != before) {
        // Asked before the user changed it: what came back is already old.
        // (Opening the activity list is such a change, and what was new
        // stays marked there.)
        if (path != '/activity') _renewed.add(path);
        return;
      }
      kept!.put(key, body);
      if (body == last || !KeptAnswers.redraws(path)) return;
      _fresh[key] = body;
      _renewed.add(path);
    } catch (_) {
      // Offline: last time's will do. A session that ended has signed out.
    }
  }

  /// Whose session [token] is (its `sub`): kept answers are never shown to
  /// anyone else.
  static String? _who(String? token) {
    try {
      final body = base64Url.normalize(token!.split('.')[1]);
      return (jsonDecode(utf8.decode(base64Url.decode(body))) as Map)['sub']
          as String?;
    } catch (_) {
      return null;
    }
  }

  /// A change was sent to [path]: answers it touches are out of date.
  void _changed(String path) {
    final kept = this.kept;
    if (kept == null) return;
    final paths = KeptAnswers.touchedBy(path);
    for (final p in paths) {
      _changes[p] = (_changes[p] ?? 0) + 1;
    }
    _fresh.removeWhere((k, _) => paths.contains(KeptAnswers.pathOf(k)));
    kept.drop(paths);
  }

  Future<dynamic> post(String path, [Object? body]) =>
      _call('POST', path, body: body);

  Future<dynamic> put(String path, [Object? body]) =>
      _call('PUT', path, body: body);

  Future<dynamic> patch(String path, [Object? body]) =>
      _call('PATCH', path, body: body);

  Future<dynamic> delete(String path, [Object? body]) =>
      _call('DELETE', path, body: body);

  /// PUTs raw bytes to a one-time signed upload URL the API handed out. The
  /// image never passes through the API server.
  Future<void> upload(
    String uploadUrl,
    Uint8List bytes, {
    required String contentType,
  }) async {
    final http.Response res;
    try {
      res = await _http
          .put(
            Uri.parse(uploadUrl),
            headers: {...uploadHeaders, 'Content-Type': contentType},
            body: bytes,
          )
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw const ApiException(0, 'Upload timed out');
    } on SocketException {
      throw const ApiException(0, 'No connection');
    } on http.ClientException catch (e) {
      throw ApiException(0, e.message);
    }
    if (res.statusCode >= 300) {
      throw ApiException(res.statusCode, 'Upload failed (${res.statusCode})');
    }
  }

  Uri _uri(String path, Map<String, String>? query) {
    final rel = path.startsWith('/') ? path.substring(1) : path;
    final uri = _base.resolve(rel);
    return query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: query);
  }

  Future<dynamic> _call(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    if (method != 'GET') _changed(path);
    try {
      final answer = await _send(method, path, query: query, body: body);
      if (method != 'GET') _changed(path);
      return answer;
    } on ApiException catch (e) {
      onFailure?.call(method, path, e.status);
      rethrow;
    }
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool retried = false,
    bool waited = false,
  }) async {
    final needsAuth = !_publicPaths.contains(path);
    final token = _auth.accessToken;
    if (needsAuth && token == null) {
      throw const ApiException(401, 'Not signed in');
    }

    final req = http.Request(method, _uri(path, query))
      ..headers['Accept'] = 'application/json';
    if (needsAuth) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }

    final http.Response res;
    try {
      res = await http.Response.fromStream(
        await _http.send(req).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(0, 'Request timed out');
    } on SocketException {
      throw const ApiException(0, 'No connection');
    } on http.ClientException catch (e) {
      throw ApiException(0, e.message);
    }

    if (res.statusCode == 401 && needsAuth && !retried) {
      if (await _auth.refresh()) {
        return _send(method, path, query: query, body: body, retried: true);
      }
      await _auth.signOut();
      throw _error(res);
    }
    if (res.statusCode == 401 && needsAuth) {
      await _auth.signOut();
      throw _error(res);
    }
    // A spent allowance or a full queue won't clear in seconds: say so now.
    if (res.statusCode == 429 && !waited && _error(res).code == null) {
      final wait = _retryAfter(res);
      if (wait != null && wait <= _maxSilentWait) {
        await Future<void>.delayed(wait);
        return _send(
          method,
          path,
          query: query,
          body: body,
          retried: retried,
          waited: true,
        );
      }
    }
    if (res.statusCode >= 400) throw _error(res);
    if (res.statusCode == 204 || res.body.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      throw ApiException(res.statusCode, 'Unexpected response from the API');
    }
  }

  static Duration? _retryAfter(http.Response res) {
    final v = int.tryParse(res.headers['retry-after'] ?? '');
    return v == null ? null : Duration(seconds: v);
  }

  static ApiException _error(http.Response res) {
    var message = 'Request failed (${res.statusCode})';
    var details = const <String>[];
    String? code;
    try {
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      if (json is Map) {
        final e = json['error'];
        if (e is String && e.isNotEmpty) message = e;
        code = json['code'] as String?;
        final d = json['details'];
        if (d is List) details = [for (final x in d) '$x'];
      }
    } on FormatException {
      // Not JSON (a proxy error page): keep the generic message.
    }
    if (kDebugMode) {
      debugPrint(
        '[api] ${res.request?.method} ${res.request?.url.path} '
        '→ ${res.statusCode}: $message',
      );
    }
    return ApiException(
      res.statusCode,
      message,
      details: details,
      retryAfter: _retryAfter(res),
      code: code,
    );
  }
}
