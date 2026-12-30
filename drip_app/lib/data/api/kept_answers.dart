import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// The server's last answers to what the app opens on, kept in the phone's
/// cache folder. A screen shows the last one at once while a new one comes
/// (see `ApiClient.get`), so opening Drip never waits on the network twice
/// for the same thing.
///
/// Answers belong to one account: the key starts with whose they are.
class KeptAnswers {
  KeptAnswers(this._file);

  /// Where it can't be kept (tests, the web): works, forgets at the end.
  KeptAnswers.memory() : _file = null;

  final File? _file;
  final _all = <String, ({int at, String body})>{};
  Timer? _saving;
  Future<void> _lastSave = Future.value();

  /// Opens what was kept. Never throws: without it the app just asks.
  static Future<KeptAnswers> open() async {
    try {
      final dir = await getTemporaryDirectory();
      final kept = KeptAnswers(File('${dir.path}/answers.json'));
      await kept.load();
      return kept;
    } catch (_) {
      return KeptAnswers.memory();
    }
  }

  @visibleForTesting
  Future<void> load() async {
    try {
      final file = _file;
      if (file == null || !await file.exists()) return;
      final raw = jsonDecode(await file.readAsString()) as Map;
      for (final e in raw.entries) {
        final v = e.value as Map;
        _all['${e.key}'] = (at: v['at'] as int, body: v['body'] as String);
      }
    } catch (_) {
      _all.clear(); // Cut short or from another version.
    }
  }

  /// How long each answer may stand in for a new one. Anything not here is
  /// always asked for.
  static const _life = <String, Duration>{
    '/meta': Duration(days: 3),
    '/me': Duration(days: 3),
    '/me/wishlist': Duration(days: 3),
    '/activity': Duration(days: 3),
    '/studio': Duration(days: 3),
    '/wardrobe/items': Duration(days: 3),
    '/colour/seasons': Duration(days: 7),
    // Prices and stock are in here.
    '/studio/pieces': Duration(hours: 18),
  };

  /// Links to private pictures stop working after an hour.
  static const _signedLife = Duration(minutes: 50);

  /// Bigger than this isn't worth reading at every launch.
  static const _maxBody = 400 * 1024;

  /// Whether an answer is worth keeping: the first page of what the app opens
  /// on, not every page and search after it.
  static bool keeps(String path, Map<String, String>? query) =>
      _life.containsKey(path) &&
      !(query?.containsKey('cursor') ?? false) &&
      (path != '/studio/pieces' || query?['source'] == 'catalog');

  /// Catalogue lists don't change under someone who is looking at them: the
  /// new one is for next time.
  static bool redraws(String path) =>
      path != '/studio/pieces' && path != '/meta' && path != '/colour/seasons';

  static String key(String who, String path, Map<String, String>? query) {
    final q = (query?.entries.toList() ?? [])
      ..sort((a, b) => a.key.compareTo(b.key));
    return '$who $path?${q.map((e) => '${e.key}=${e.value}').join('&')}';
  }

  static String pathOf(String key) =>
      key.substring(key.indexOf(' ') + 1, key.indexOf('?'));

  static bool _signed(String body) =>
      body.contains('X-Goog-Signature') || body.contains('token=');

  String? read(String key) {
    final v = _all[key];
    if (v == null) return null;
    final age = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(v.at),
    );
    final life = _signed(v.body) ? _signedLife : _life[pathOf(key)]!;
    return age.isNegative || age > life ? null : v.body;
  }

  void put(String key, String body) {
    if (body.length > _maxBody) {
      _all.remove(key);
    } else {
      _all[key] = (at: DateTime.now().millisecondsSinceEpoch, body: body);
    }
    _save();
  }

  /// The answers a change sent to [path] puts out of date.
  static Set<String> touchedBy(String path) {
    bool at(String root) => path == root || path.startsWith('$root/');
    // Viewing a fit and sending a report change nothing that is shown.
    if (path.endsWith('/signal') || at('/reports')) return const {};
    if (at('/outfits') || at('/studio')) return const {'/studio'};
    if (at('/me/wishlist')) return const {'/me/wishlist', '/me'};
    if (at('/me/followers')) return const {'/me', '/activity'};
    if (at('/me')) return const {'/me'};
    if (at('/wardrobe')) return const {'/wardrobe/items'};
    if (at('/activity')) return const {'/activity'};
    if (at('/gen')) return const {'/studio', '/me'};
    // Anything else could be about anything of the account's.
    return {
      for (final p in _life.keys)
        if (redraws(p)) p,
    };
  }

  /// Forgets the answers at [paths].
  void drop(Set<String> paths) {
    if (paths.isEmpty) return;
    _all.removeWhere((k, _) => paths.contains(pathOf(k)));
    _save();
  }

  Future<void> clear() async {
    _saving?.cancel();
    _all.clear();
    await _lastSave;
    try {
      await _file?.delete();
    } catch (_) {}
  }

  void _save() {
    if (_file == null) return;
    // Answers come in bursts: written once, after them.
    _saving?.cancel();
    _saving = Timer(const Duration(seconds: 2), flush);
  }

  @visibleForTesting
  Future<void> flush() => _lastSave = _lastSave.then((_) => _write());

  Future<void> _write() async {
    final file = _file;
    if (file == null) return;
    try {
      final text = jsonEncode({
        for (final e in _all.entries)
          e.key: {'at': e.value.at, 'body': e.value.body},
      });
      final part = File('${file.path}.part');
      await part.writeAsString(text, flush: true);
      await part.rename(file.path);
    } catch (_) {
      // A full disk: asked for again next time.
    }
  }
}
