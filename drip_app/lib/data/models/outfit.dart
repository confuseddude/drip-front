import 'tryon.dart';

/// A complete look: the unit of the Fashion Scroll and Home (the API's
/// `Outfit`), also shown on Fit Analysis, Saved Looks and profiles.
///
/// API fits are either `collage` (flat-lay of cut-out garments) or `photo`
/// (someone wearing the fit). Drip curates most of them; one a user published
/// from the Studio carries its [creator]. An older server sends no title, so
/// [title] falls back to the colour story or the first piece.
class Outfit {
  const Outfit({
    required this.id,
    required this.title,
    required this.image,
    required this.price,
    required this.rate,
    required this.creatorHandle,
    this.kind = 'photo',
    this.tags = const [],
    this.categories = const [],
    this.pieces = const [],
    this.hotspots = const [],
    this.season = const [],
    this.colourStory,
    this.formality,
    this.budgetBand,
    this.description,
    this.palette = const [],
    this.imageSmall,
    this.imageLayer,
    this.tint,
    this.brands = const [],
    this.wornImage,
    this.creator,
    this.caption,
    this.category,
    this.likeCount = 0,
    this.isLiked = false,
  });

  final String id;
  final String title;
  final String image;

  /// Total in INR (0 when no piece is priced).
  final int price;

  /// Drip rate / score (0–100).
  final int rate;
  final String creatorHandle;

  /// `collage` | `photo`.
  final String kind;
  final List<String> tags;

  /// Discover categories the look belongs to (Y2K, STREET, ...).
  final List<String> categories;
  final List<OutfitPiece> pieces;
  final List<Hotspot> hotspots;
  final List<String> season;
  final String? colourStory;

  /// 1 (casual) – 5 (formal).
  final int? formality;

  /// Where the fit sits against the user's budget, as `GET /scroll` ranks
  /// it: `in`, `stretch` (a little over) or `over`. Null when the server
  /// doesn't say (unpriced, no budget, or before the backend sends it).
  final String? budgetBand;
  final bool isLiked;

  /// One or two plain sentences about the fit (server-written).
  final String? description;

  /// The fit's colours by name, for painting [description].
  final List<FitColour> palette;

  /// About 480 px wide, for tiles. Use [thumb].
  final String? imageSmall;

  /// The collage on a transparent ground, to sit on the theme's own backdrop.
  final String? imageLayer;

  /// The collage's own ground colour (0xFFRRGGBB).
  final int? tint;

  /// Brand ids in the fit.
  final List<String> brands;

  /// The user wearing this fit, once they've tried it on.
  final String? wornImage;

  /// Who made it, for a fit a user published. Null for Drip's own.
  final FitCreator? creator;

  /// The creator's own line about it.
  final String? caption;

  /// The occasion its creator filed it under (a `/meta` id).
  final String? category;
  final int likeCount;

  /// Whether a piece of brand [id] is in it.
  bool hasBrand(String id) =>
      brands.contains(id) || pieces.any((p) => p.brandId == id);

  String get thumb => imageSmall ?? image;

  bool get isCollage => kind == 'collage';

  int get totalPrice => pieces.fold(0, (sum, p) => sum + p.price);

  Outfit copyWith({bool? isLiked, String? wornImage}) => Outfit(
    id: id,
    title: title,
    image: image,
    price: price,
    rate: rate,
    creatorHandle: creatorHandle,
    kind: kind,
    tags: tags,
    categories: categories,
    pieces: pieces,
    hotspots: hotspots,
    season: season,
    colourStory: colourStory,
    formality: formality,
    budgetBand: budgetBand,
    description: description,
    palette: palette,
    imageSmall: imageSmall,
    imageLayer: imageLayer,
    tint: tint,
    brands: brands,
    wornImage: wornImage ?? this.wornImage,
    creator: creator,
    caption: caption,
    category: category,
    likeCount: likeCount,
    isLiked: isLiked ?? this.isLiked,
  );

  /// From the API wire shape (`docs/API.md`, "Scroll").
  factory Outfit.fromJson(Map<String, dynamic> json) {
    final pieces = [
      for (final p in (json['pieces'] as List?) ?? const [])
        if (p is Map) OutfitPiece.fromJson(p.cast<String, dynamic>()),
    ];
    final colourStory = json['colourStory'] as String?;
    final season = [
      for (final s in (json['season'] as List?) ?? const []) '$s',
    ];
    final formality = (json['formality'] as num?)?.toInt();
    final creator = json['source'] == 'creator'
        ? FitCreator.fromJson(json['creator'])
        : null;
    return Outfit(
      id: json['id'] as String,
      title: (json['title'] as String?)?.trim().isNotEmpty ?? false
          ? (json['title'] as String).trim()
          : _titleFor(colourStory, pieces),
      image: json['image'] as String? ?? '',
      price: moneyAmount(json['price']) ?? 0,
      rate: (json['dripRate'] as num?)?.round() ?? 0,
      creatorHandle: creator?.username ?? 'drip',
      kind: json['kind'] as String? ?? 'collage',
      pieces: pieces,
      hotspots: [
        for (final h in (json['hotspots'] as List?) ?? const [])
          if (h is Map) Hotspot.fromJson(h.cast<String, dynamic>()),
      ],
      season: season,
      colourStory: colourStory,
      formality: formality,
      budgetBand: json['budgetBand'] as String?,
      description: json['description'] as String?,
      palette: FitColour.listFrom(json['palette']),
      imageSmall: json['imageSmall'] as String?,
      imageLayer: json['imageLayer'] as String?,
      tint: FitColour.parseHex(json['tint']),
      brands: [for (final b in (json['brands'] as List?) ?? const []) '$b'],
      wornImage: json['wornImage'] as String?,
      creator: creator,
      caption: json['caption'] as String?,
      category: json['category'] as String?,
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      tags: [
        if (formality != null) formalityLabel(formality),
        for (final s in season)
          if (s != 'all-season') s,
      ],
    );
  }

  static String _titleFor(String? colourStory, List<OutfitPiece> pieces) {
    if (colourStory != null && colourStory.trim().isNotEmpty) {
      return colourStory.trim();
    }
    final named = pieces.map((p) => p.name).where((n) => n.isNotEmpty);
    if (named.isNotEmpty) return named.first;
    return 'Drip fit';
  }

  static String formalityLabel(int f) => switch (f) {
    <= 1 => 'casual',
    2 => 'relaxed',
    3 => 'smart',
    4 => 'dressy',
    _ => 'formal',
  };
}

/// The person behind a published fit.
class FitCreator {
  const FitCreator({
    required this.username,
    this.displayName = '',
    this.avatarUrl,
    this.isFollowing = false,
  });
  final String username;
  final String displayName;
  final String? avatarUrl;
  final bool isFollowing;

  String get name => displayName.isEmpty ? '@$username' : displayName;

  /// Null when the account has no username (there's nobody to name).
  static FitCreator? fromJson(Object? json) {
    if (json is! Map) return null;
    final username = json['username'];
    if (username is! String || username.isEmpty) return null;
    return FitCreator(
      username: username,
      displayName: (json['displayName'] as String? ?? '').trim(),
      avatarUrl: json['avatarUrl'] as String?,
      isFollowing: json['isFollowing'] as bool? ?? false,
    );
  }
}

/// `{ amount, currency }` → amount (INR for the beta). Null when unpriced.
int? moneyAmount(Object? json) =>
    json is Map ? (json['amount'] as num?)?.round() : null;

/// A single garment inside an [Outfit] (Fit Analysis "garment calibration spec").
class OutfitPiece {
  const OutfitPiece({
    required this.slot,
    required this.name,
    required this.brand,
    required this.price,
    this.image,
    this.buyUrl,
    this.id,
    this.subcategory,
    this.owned = false,
    this.brandId,
    this.merchant,
    this.hex,
    this.imageSmall,
  });

  /// TOP / BOTTOM / SHOES… (upper-case for display).
  final String slot;
  final String name;

  /// The store ("Snitch"); empty when unknown.
  final String brand;
  final int price;
  final String? image;
  final String? buyUrl;

  /// The catalogue garment's id, when the API sends it (it's what saving to
  /// the wardrobe or the Studio needs); else it's matched by its cut-out.
  final String? id;

  /// What it is, finer than [slot]: "jeans", "sneakers", "bag".
  final String? subcategory;

  /// The user already owns this piece or one very like it (matched against
  /// their wardrobe by the server). False until the API sends it.
  final bool owned;

  final String? brandId;

  /// The shopping app that sells it (an id from `GET /meta.shoppingApps`).
  final String? merchant;

  /// Its main colour (0xFFRRGGBB).
  final int? hex;
  final String? imageSmall;

  factory OutfitPiece.fromJson(Map<String, dynamic> json) {
    final category = (json['category'] as String? ?? '').toUpperCase();
    return OutfitPiece(
      slot: category.isEmpty ? 'PIECE' : category,
      name: json['name'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      price: moneyAmount(json['price']) ?? 0,
      image: json['image'] as String?,
      buyUrl: json['buyUrl'] as String?,
      id: (json['garmentId'] ?? json['id']) as String?,
      subcategory: json['subcategory'] as String?,
      owned: json['owned'] as bool? ?? false,
      brandId: json['brandId'] as String?,
      merchant: json['merchant'] as String?,
      hex: FitColour.parseHex(json['hex']),
      imageSmall: json['imageSmall'] as String?,
    );
  }
}

/// A tappable annotation drawn on the outfit hero image.
class Hotspot {
  const Hotspot({
    required this.label,
    required this.x,
    required this.y,
    this.highlighted = false,
    this.filled = false,
    this.slot = '',
  });

  final String label;

  /// The garment's slot in the fit (`top`, `shoes`…); empty when unknown.
  final String slot;

  /// Position as a fraction of the image (0–1).
  final double x;
  final double y;
  final bool highlighted;

  /// Filled pill (active hotspot) vs. outlined text callout.
  final bool filled;

  factory Hotspot.fromJson(Map<String, dynamic> json) => Hotspot(
    label: (json['label'] as String? ?? '').toUpperCase(),
    x: (json['x'] as num?)?.toDouble() ?? 0.5,
    y: (json['y'] as num?)?.toDouble() ?? 0.5,
    slot: json['slot'] as String? ?? '',
  );
}
