import 'outfit.dart';

/// What to try on: exactly one of a feed fit, a Studio fit, loose pieces, or
/// an earlier result to restage in another scene (`POST /gen`).
class TryOnRequest {
  const TryOnRequest.fit(String id, {this.title, this.image, this.sceneId})
    : fitId = id,
      userFitId = null,
      garmentIds = const [],
      genId = null;
  const TryOnRequest.userFit(String id, {this.title, this.image, this.sceneId})
    : fitId = null,
      userFitId = id,
      garmentIds = const [],
      genId = null;
  const TryOnRequest.pieces(
    this.garmentIds, {
    this.title,
    this.image,
    this.sceneId,
  }) : fitId = null,
       userFitId = null,
       genId = null;
  const TryOnRequest.restage(String id, {this.title, this.image, this.sceneId})
    : fitId = null,
      userFitId = null,
      garmentIds = const [],
      genId = id;

  final String? fitId;
  final String? userFitId;
  final List<String> garmentIds;
  final String? genId;

  /// A photo-studio scene from `GET /meta.scenes`; null = plain studio.
  final String? sceneId;

  /// Shown on the queue card until the server answers; never sent.
  final String? title;
  final String? image;

  Map<String, dynamic> toJson() => {
    'fitId': ?fitId,
    'userFitId': ?userFitId,
    if (garmentIds.isNotEmpty) 'garmentIds': garmentIds,
    'genId': ?genId,
    'sceneId': ?sceneId,
    'kind': genId != null || sceneId != null ? 'photo' : 'tryon',
  };

  /// Two taps on the same thing are one try-on.
  String get key =>
      '${fitId ?? userFitId ?? genId ?? garmentIds.join(',')}|${sceneId ?? ''}';
}

enum TryOnStatus {
  queued,
  running,
  done,
  failed,

  /// Nothing could render it: the flat-lay is shown and the credit came back.
  fellBack;

  static TryOnStatus parse(Object? v) => switch (v) {
    'running' => running,
    'done' => done,
    'failed' => failed,
    'fell_back' => fellBack,
    _ => queued,
  };
}

/// One picture of the user in a fit, waiting or finished (`GenJob`).
class TryOnJob {
  const TryOnJob({
    required this.id,
    required this.status,
    this.kind = 'tryon',
    this.sceneId,
    this.fitId,
    this.userFitId,
    this.garmentIds = const [],
    this.title,
    this.outfitImage,
    this.outputUrl,
    this.createdAt,
    this.position,
    this.errorCode,
  });

  final String id;
  final TryOnStatus status;

  /// `tryon` | `photo` (made in the photo studio).
  final String kind;
  final String? sceneId;
  final String? fitId;
  final String? userFitId;
  final List<String> garmentIds;
  final String? title;
  final String? outfitImage;

  /// A signed URL that expires within the hour: show it, don't store it.
  final String? outputUrl;
  final DateTime? createdAt;

  /// Place in the user's own queue, 1 = next.
  final int? position;

  /// Why there's no picture (`blocked`, `photo_many_people`, `busy`…).
  final String? errorCode;

  bool get isFinished =>
      status != TryOnStatus.queued && status != TryOnStatus.running;
  bool get isReady => status == TryOnStatus.done && outputUrl != null;

  /// Whether this is the picture [r] asks for.
  bool isFor(TryOnRequest r) =>
      sceneId == r.sceneId &&
      (r.fitId != null
          ? fitId == r.fitId
          : r.userFitId != null
          ? userFitId == r.userFitId
          : r.garmentIds.isNotEmpty &&
                garmentIds.length == r.garmentIds.length &&
                garmentIds.toSet().containsAll(r.garmentIds));

  /// The name and picture of what was asked for, until the server has them.
  TryOnJob describedBy(TryOnRequest r) => _with(r.title, r.image);
  TryOnJob describedLike(TryOnJob o) => _with(o.title, o.outfitImage);

  TryOnJob _with(String? title, String? image) => TryOnJob(
    id: id,
    status: status,
    kind: kind,
    sceneId: sceneId,
    fitId: fitId,
    userFitId: userFitId,
    garmentIds: garmentIds,
    title: this.title ?? title,
    outfitImage: outfitImage ?? image,
    outputUrl: outputUrl,
    createdAt: createdAt,
    position: position,
    errorCode: errorCode,
  );

  /// Made in the photo studio. A plain try-on has the `studio` backdrop.
  bool get isPhoto => kind == 'photo';

  factory TryOnJob.fromJson(Map<String, dynamic> json) => TryOnJob(
    id: '${json['id'] ?? json['jobId']}',
    status: TryOnStatus.parse(json['status']),
    kind: json['kind'] as String? ?? 'tryon',
    sceneId: json['sceneId'] as String?,
    fitId: json['fitId'] as String?,
    userFitId: json['userFitId'] as String?,
    garmentIds: [
      for (final g in (json['garmentIds'] as List?) ?? const []) '$g',
    ],
    title: json['title'] as String?,
    outfitImage: json['outfitImage'] as String?,
    outputUrl: json['outputUrl'] as String?,
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    position: (json['position'] as num?)?.toInt(),
    errorCode: json['errorCode'] as String?,
  );
}

/// Try-ons used this month.
class TryOnAllowance {
  const TryOnAllowance({
    required this.used,
    required this.limit,
    this.resetsAt,
  });
  final int used;
  final int limit;
  final DateTime? resetsAt;
  int get remaining => limit - used < 0 ? 0 : limit - used;

  static TryOnAllowance? fromJson(Object? json) {
    if (json is! Map) return null;
    return TryOnAllowance(
      used: (json['used'] as num?)?.toInt() ?? 0,
      limit: (json['limit'] as num?)?.toInt() ?? 0,
      resetsAt: DateTime.tryParse(json['resetsAt'] as String? ?? ''),
    );
  }
}

/// The full-body picture of the user every try-on dresses (`/me/model`).
class UserModel {
  const UserModel({
    this.status = 'none',
    this.imageUrl,
    this.views = const [],
    this.photoCount = 0,
    this.errorCode,
  });

  /// `none | building | ready | failed`.
  final String status;
  final String? imageUrl;

  /// Front, side and back (Main Character plan).
  final List<String> views;
  final int photoCount;

  /// Why the last build failed (`photo_no_person`, `busy`…).
  final String? errorCode;

  bool get isReady => status == 'ready' && imageUrl != null;
  bool get isBuilding => status == 'building';

  factory UserModel.fromJson(Object? json) {
    if (json is! Map) return const UserModel();
    return UserModel(
      status: json['status'] as String? ?? 'none',
      imageUrl: json['imageUrl'] as String?,
      views: [for (final v in (json['views'] as List?) ?? const []) '$v'],
      photoCount: (json['photoCount'] as num?)?.toInt() ?? 0,
      errorCode: json['errorCode'] as String?,
    );
  }
}

/// A plan from `GET /meta.plans`. Names, limits and prices are the server's.
class DripPlan {
  const DripPlan({
    required this.id,
    required this.name,
    this.tagline = '',
    this.tryOnsPerMonth = 3,
    this.features = const [],
    this.priceInr,
  });
  final String id;
  final String name;
  final String tagline;
  final int tryOnsPerMonth;
  final List<String> features;

  /// Null until the founder prices it: say "Price soon", never sell it.
  final int? priceInr;

  static const free = DripPlan(id: 'free', name: 'Drip');

  factory DripPlan.fromJson(Map<String, dynamic> json) => DripPlan(
    id: json['id'] as String? ?? 'free',
    name: json['name'] as String? ?? 'Drip',
    tagline: json['tagline'] as String? ?? '',
    tryOnsPerMonth: (json['tryOnsPerMonth'] as num?)?.toInt() ?? 3,
    features: [for (final f in (json['features'] as List?) ?? const []) '$f'],
    priceInr: (json['priceInr'] as num?)?.toInt(),
  );
}

/// A store the user may have on their phone (`GET /meta.shoppingApps`).
class ShoppingApp {
  const ShoppingApp({
    required this.id,
    required this.label,
    this.androidPackage,
    this.domains = const [],
  });
  final String id;
  final String label;
  final String? androidPackage;
  final List<String> domains;

  factory ShoppingApp.fromJson(Map<String, dynamic> json) => ShoppingApp(
    id: '${json['id']}',
    label: '${json['label'] ?? json['id']}',
    androidPackage: json['androidPackage'] as String?,
    domains: [for (final d in (json['domains'] as List?) ?? const []) '$d'],
  );
}

/// A brand with live fits (`GET /meta.brands`), for the brand filter.
class BrandOption {
  const BrandOption({
    required this.id,
    required this.label,
    this.fitCount = 0,
    this.pieceCount = 0,
    this.logo,
  });
  final String id;
  final String label;
  final int fitCount;
  final int pieceCount;
  final String? logo;

  factory BrandOption.fromJson(Map<String, dynamic> json) => BrandOption(
    id: '${json['id']}',
    label: '${json['label'] ?? json['id']}',
    fitCount: (json['fitCount'] as num?)?.toInt() ?? 0,
    pieceCount: (json['pieceCount'] as num?)?.toInt() ?? 0,
    logo: json['logo'] as String?,
  );
}

/// A named colour in a fit, for painting its description.
class FitColour {
  const FitColour(this.hex, this.name);
  final int hex; // 0xFFRRGGBB
  final String name;

  static int? parseHex(Object? v) {
    if (v is! String) return null;
    final h = v.replaceFirst('#', '');
    final n = h.length == 6 ? int.tryParse(h, radix: 16) : null;
    return n == null ? null : 0xFF000000 | n;
  }

  static List<FitColour> listFrom(Object? json) => [
    for (final c in (json as List?) ?? const [])
      if (c is Map && parseHex(c['hex']) != null)
        FitColour(parseHex(c['hex'])!, '${c['name'] ?? ''}'),
  ];
}

/// Something the user wants (`/me/wishlist`, `/users/:username/wishlist`).
class WishlistItem {
  const WishlistItem({
    required this.id,
    required this.title,
    this.garmentId,
    this.brand,
    this.image,
    this.price,
    this.buyUrl,
    this.note,
    this.size,
    this.addedAt,
  });
  final String id;
  final String title;
  final String? garmentId;
  final String? brand;
  final String? image;
  final int? price;
  final String? buyUrl;
  final String? note;
  final String? size;
  final DateTime? addedAt;

  factory WishlistItem.fromJson(Map<String, dynamic> json) => WishlistItem(
    id: '${json['id']}',
    title: json['title'] as String? ?? '',
    garmentId: json['garmentId'] as String?,
    brand: json['brand'] as String?,
    image: json['image'] as String?,
    price: moneyAmount(json['price']),
    buyUrl: json['buyUrl'] as String?,
    note: json['note'] as String?,
    size: json['size'] as String?,
    addedAt: DateTime.tryParse(json['addedAt'] as String? ?? ''),
  );
}
