import 'tryon.dart';

/// A `{ id, label }` option from `GET /meta`.
class MetaOption {
  const MetaOption(this.id, this.label, {this.blurb = ''});
  final String id;
  final String label;

  /// A line about it, for the lists that have one (photo studio scenes).
  final String blurb;

  static List<MetaOption> listFrom(Object? json) => [
    for (final o in (json as List?) ?? const [])
      if (o is Map)
        MetaOption(
          '${o['id']}',
          '${o['label'] ?? o['id']}',
          blurb: '${o['blurb'] ?? ''}',
        ),
  ];
}

/// The lists the app renders, owned by the server so the app never sends a
/// value the backend doesn't understand (`GET /meta`, cached for an hour).
class AppMeta {
  const AppMeta({
    required this.occasions,
    required this.vibes,
    required this.moods,
    required this.discoverCategories,
    required this.slots,
    required this.colourFamilies,
    required this.seasons,
    required this.scenes,
    required this.currency,
    required this.genCreditsPerUser,
    this.plans = const [],
    this.shoppingApps = const [],
    this.brands = const [],
  });

  final List<MetaOption> occasions;
  final List<MetaOption> vibes;
  final List<MetaOption> moods;
  final List<MetaOption> discoverCategories;

  /// Garment slots: `top | bottom | outer | dress | shoes | accessory`.
  final List<String> slots;
  final List<String> colourFamilies;
  final List<String> seasons;
  final List<MetaOption> scenes;
  final String currency;
  final int genCreditsPerUser;

  /// Empty from an older backend: hide what depends on them.
  final List<DripPlan> plans;
  final List<ShoppingApp> shoppingApps;
  final List<BrandOption> brands;

  factory AppMeta.fromJson(Map<String, dynamic> json) {
    List<String> strings(Object? v) => [
      for (final s in (v as List?) ?? const []) '$s',
    ];
    List<T> objects<T>(Object? v, T Function(Map<String, dynamic>) make) => [
      for (final o in (v as List?) ?? const [])
        if (o is Map) make(o.cast<String, dynamic>()),
    ];
    return AppMeta(
      occasions: MetaOption.listFrom(json['occasions']),
      vibes: MetaOption.listFrom(json['vibes']),
      moods: MetaOption.listFrom(json['moods']),
      discoverCategories: MetaOption.listFrom(json['discoverCategories']),
      slots: strings(json['slots']),
      colourFamilies: strings(json['colourFamilies']),
      seasons: strings(json['seasons']),
      scenes: MetaOption.listFrom(json['scenes']),
      currency: json['currency'] as String? ?? 'INR',
      genCreditsPerUser: (json['genCreditsPerUser'] as num?)?.toInt() ?? 3,
      plans: objects(json['plans'], DripPlan.fromJson),
      shoppingApps: objects(json['shoppingApps'], ShoppingApp.fromJson),
      brands: objects(json['brands'], BrandOption.fromJson),
    );
  }
}
