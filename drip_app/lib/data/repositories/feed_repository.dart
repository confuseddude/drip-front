import '../api/api_client.dart';
import '../mock/mock_content.dart';
import '../models/notice.dart';
import '../models/outfit.dart';
import '../models/stylist.dart';

/// One page of the Fashion Scroll. [nextCursor] is opaque; null means the end
/// of the feed.
class FeedPage {
  const FeedPage({required this.items, this.nextCursor, this.raw});
  final List<Outfit> items;
  final String? nextCursor;

  /// The page as the server sent it, for keeping on the phone.
  final Map<String, dynamic>? raw;

  factory FeedPage.fromJson(Map<String, dynamic> json) => FeedPage(
    items: [
      for (final o in (json['items'] as List?) ?? const [])
        if (o is Map) Outfit.fromJson(o.cast<String, dynamic>()),
    ],
    nextCursor: json['nextCursor'] as String?,
    raw: json,
  );
}

/// One page of a Home shelf (tops, shoes…).
class PiecePage {
  const PiecePage({this.items = const [], this.nextCursor});
  final List<StudioPiece> items;
  final String? nextCursor;
}

/// The Fashion Scroll (and Home's fresh fits): ranked, not-seen `Outfit`s.
abstract interface class FeedRepository {
  /// One page, from [cursor]. With an [occasion] (a `/meta` id) the server
  /// keeps only fits inside its formality band; with a [brand] (a
  /// `/meta.brands` id) only fits with that brand in them, the ones made of
  /// nothing else first. The mock filters by neither.
  Future<FeedPage> page({String? cursor, String? occasion, String? brand});

  /// `open | skip | like | unlike | save`, with how long the card was on
  /// screen. Trains the ranking; failures are ignored by callers.
  Future<void> signal(String outfitId, String action, {int? dwellMs});

  /// Loose pieces of one kind ([slot]: `top`, `shoes`…) for Home's shelves.
  /// [gender] is `men` or `women` (unisex always comes too); null is both.
  Future<PiecePage> pieces(
    String slot, {
    String? cursor,
    String? brand,
    String? gender,
  });

  /// The newest activity, for the bell on Home.
  Future<List<Notice>> notices();

  /// The bell was opened: everything in it has been seen.
  Future<void> markNoticesRead();
}

class ApiFeedRepository implements FeedRepository {
  ApiFeedRepository(this._api);
  final ApiClient _api;

  @override
  Future<FeedPage> page({
    String? cursor,
    String? occasion,
    String? brand,
  }) async {
    final json = await _api.get(
      '/scroll',
      query: {'cursor': ?cursor, 'occasion': ?occasion, 'brand': ?brand},
    ) as Map;
    return FeedPage.fromJson(json.cast<String, dynamic>());
  }

  @override
  Future<void> signal(String outfitId, String action, {int? dwellMs}) =>
      _api.post('/outfits/$outfitId/signal', {
        'action': action,
        'dwellMs': ?dwellMs,
      });

  @override
  Future<PiecePage> pieces(
    String slot, {
    String? cursor,
    String? brand,
    String? gender,
  }) async {
    final json = await _api.get(
      '/studio/pieces',
      query: {
        // `slot` is what the server has always read; `category` is its name
        // in the new contract.
        'slot': slot,
        'category': slot,
        'source': 'catalog',
        'limit': '12',
        'cursor': ?cursor,
        'brand': ?brand,
        'gender': ?gender,
      },
    ) as Map;
    return PiecePage(
      items: [
        for (final p in (json['items'] ?? json['pieces']) as List? ?? const [])
          if (p is Map && p['id'] is String)
            StudioPiece.fromJson(p.cast<String, dynamic>()),
      ],
      nextCursor: json['nextCursor'] as String?,
    );
  }

  @override
  Future<List<Notice>> notices() async {
    final json = await _api.get('/activity') as Map;
    return [
      for (final i in (json['items'] as List?) ?? const [])
        if (i is Map) ?Notice.fromJson(i.cast<String, dynamic>()),
    ];
  }

  @override
  Future<void> markNoticesRead() =>
      _api.post('/activity/read', const <String, dynamic>{});
}

/// Fixture feed for tests: the mock catalogue, three to a page.
class MockFeedRepository implements FeedRepository {
  MockFeedRepository({
    List<Outfit>? outfits,
    this.pageSize = 3,
    this.notes = const [],
  }) : _outfits = outfits ?? MockContent.outfits;

  final List<Outfit> _outfits;
  final int pageSize;
  final signals = <(String, String)>[];
  final List<Notice> notes;
  bool notesRead = false;

  @override
  Future<FeedPage> page({
    String? cursor,
    String? occasion,
    String? brand,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final start = int.tryParse(cursor ?? '0') ?? 0;
    final end = (start + pageSize).clamp(0, _outfits.length);
    return FeedPage(
      items: _outfits.sublist(start, end),
      nextCursor: end < _outfits.length ? '$end' : null,
    );
  }

  @override
  Future<void> signal(String outfitId, String action, {int? dwellMs}) async {
    signals.add((outfitId, action));
  }

  @override
  Future<PiecePage> pieces(
    String slot, {
    String? cursor,
    String? brand,
    String? gender,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    return PiecePage(
      items: [
        for (final p in MockContent.studioPieces)
          if (StudioSlots.slot(p.category) == slot) p,
      ],
    );
  }

  @override
  Future<List<Notice>> notices() async => notes;

  @override
  Future<void> markNoticesRead() async => notesRead = true;
}
