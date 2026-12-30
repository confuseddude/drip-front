import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

/// Pictures the app has downloaded, kept in the phone's cache folder so a fit
/// seen yesterday opens at once and costs no data today.
///
/// Private pictures (signed links, which carry a token) are never written.
abstract final class PictureStore {
  /// Oldest pictures go once the folder is over this.
  static const maxBytes = 160 * 1024 * 1024;

  /// Older than this, a picture still shows at once, and is checked against
  /// the server for the next time.
  static const freshFor = Duration(days: 2);

  /// Drip's own pictures never change at the same address (a new picture gets
  /// a new one), so they are never checked again.
  static bool neverChanges(String url) =>
      url.startsWith('https://storage.googleapis.com/drip-media-');

  /// Brings [url] to the phone, for when it's wanted soon. Quietly does
  /// nothing if it's here, private, not a web picture, or can't be had.
  static Future<void> keep(String url) async {
    if (!url.startsWith('http')) return;
    try {
      final file = await fileFor(url);
      if (file == null || await file.exists()) return;
      await DripPicture(url)._fetch(file);
    } catch (_) {}
  }

  static Future<Directory?>? _folder;

  /// The folder, or null where there isn't one (tests, the web).
  static Future<Directory?> get folder => _folder ??= () async {
    try {
      final cache = await getTemporaryDirectory();
      return await Directory('${cache.path}/pictures').create(recursive: true);
    } catch (_) {
      return null;
    }
  }();

  @visibleForTesting
  static set folder(Future<Directory?> v) => _folder = v;

  static bool isPrivate(String url) {
    final q = Uri.tryParse(url)?.queryParameters ?? const {};
    return q.containsKey('token') ||
        q.keys.any((k) => k.toLowerCase().startsWith('x-goog-'));
  }

  /// FNV-1a, 64 bit: a short stable name for a long address.
  static String nameFor(String url) {
    var h = (0xcbf29ce4 << 32) | 0x84222325;
    for (final c in url.codeUnits) {
      h = (h ^ c) * 0x100000001b3;
    }
    return h.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  static Future<File?> fileFor(String url) async {
    if (isPrivate(url)) return null;
    final dir = await folder;
    return dir == null ? null : File('${dir.path}/${nameFor(url)}');
  }

  static Future<void> write(File file, Uint8List bytes) async {
    // Written beside and moved in, so a half-written picture is never read.
    final part = File('${file.path}.${bytes.hashCode}.part');
    try {
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
    } catch (_) {
      // A full disk: the picture just isn't kept.
    }
  }

  /// Drops the oldest pictures over [maxBytes]. Run it when nothing else is
  /// going on.
  static Future<void> trim({int limit = maxBytes}) async {
    final dir = await folder;
    if (dir == null) return;
    try {
      final files = <(File, FileStat)>[];
      var total = 0;
      await for (final f in dir.list()) {
        if (f is! File) continue;
        final stat = await f.stat();
        files.add((f, stat));
        total += stat.size;
      }
      if (total <= limit) return;
      files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      for (final (file, stat) in files) {
        if (total <= limit * 0.8) break;
        await file.delete();
        total -= stat.size;
      }
    } catch (_) {
      // Another run, or the system, got there first.
    }
  }

  static Future<void> clear() async {
    final dir = await folder;
    try {
      await for (final f
          in dir?.list() ?? const Stream<FileSystemEntity>.empty()) {
        await f.delete();
      }
    } catch (_) {}
  }
}

/// A picture from the network, read from the phone when it's already there.
///
/// Two links to the same private picture are one picture: its token changes
/// every time the server is asked, the picture doesn't.
@immutable
class DripPicture extends ImageProvider<DripPicture> {
  DripPicture(this.url) : _same = _identity(url);

  final String url;
  final String _same;

  static String _identity(String url) =>
      PictureStore.isPrivate(url) ? url.split('?').first : url;

  static HttpClient? _shared;
  static HttpClient get _client => _shared ??= HttpClient()
    ..autoUncompress = false
    ..maxConnectionsPerHost = 8
    ..idleTimeout = const Duration(seconds: 55)
    ..connectionTimeout = const Duration(seconds: 12);

  /// A test's own [HttpOverrides] need a client made while they're in force.
  @visibleForTesting
  static void forgetClient() => _shared = null;

  @override
  Future<DripPicture> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(DripPicture key, ImageDecoderCallback decode) {
    final chunks = StreamController<ImageChunkEvent>();
    return MultiFrameImageStreamCompleter(
      codec: _load(decode).whenComplete(chunks.close),
      chunkEvents: chunks.stream,
      scale: 1,
      debugLabel: url,
      informationCollector: () => [DiagnosticsProperty<String>('Picture', url)],
    );
  }

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      final file = await PictureStore.fileFor(url);
      if (file != null) {
        final kept = await _read(file);
        if (kept != null) {
          try {
            return await decode(await ui.ImmutableBuffer.fromUint8List(kept));
          } catch (_) {
            await file.delete(); // Broken on disk: fetch it again.
          }
        }
      }
      final bytes = await _fetch(file);
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      // Don't remember the failure, so it's tried again when next shown.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  Future<Uint8List?> _read(File file) async {
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) return null;
      if (!PictureStore.neverChanges(url) &&
          DateTime.now().difference(stat.modified) > PictureStore.freshFor) {
        unawaited(_renew(file, stat.modified));
      }
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// Asks whether the picture changed since [kept] and keeps the new one.
  Future<void> _renew(File file, DateTime kept) async {
    try {
      final request = await _client.getUrl(Uri.parse(url));
      request.headers.ifModifiedSince = kept;
      final response = await request.close();
      if (response.statusCode == HttpStatus.ok) {
        await PictureStore.write(
          file,
          await consolidateHttpClientResponseBytes(response),
        );
        return;
      }
      await response.drain<void>();
      if (response.statusCode == HttpStatus.notModified) {
        await file.setLastModified(DateTime.now());
      }
    } catch (_) {
      // Offline: what's here will do.
    }
  }

  /// Pictures on their way, so two places wanting one fetch it once.
  static final _coming = <String, Future<Uint8List>>{};

  /// The picture's bytes, kept in [file] too when there is one.
  Future<Uint8List> _fetch(File? file) => _coming[_same] ??= () async {
    try {
      final bytes = await _download();
      if (file != null) unawaited(PictureStore.write(file, bytes));
      return bytes;
    } finally {
      _coming.remove(_same)?.ignore();
    }
  }();

  Future<Uint8List> _download() async {
    final uri = Uri.parse(url);
    final request = await _client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw NetworkImageLoadException(
        statusCode: response.statusCode,
        uri: uri,
      );
    }
    final bytes = await consolidateHttpClientResponseBytes(response);
    if (bytes.isEmpty) throw StateError('An empty picture: $uri');
    return bytes;
  }

  @override
  bool operator ==(Object other) =>
      other is DripPicture && other._same == _same;

  @override
  int get hashCode => _same.hashCode;

  @override
  String toString() => 'DripPicture("$url")';
}
