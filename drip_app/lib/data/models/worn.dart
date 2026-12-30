/// A day without a time: the calendar never cares about hours or zones.
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// `2026-12-28`.
String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Something the user wore, or plans to (`/wardrobe/worn`).
class WearEntry {
  const WearEntry({
    required this.id,
    required this.day,
    this.planned = false,
    this.itemIds = const [],
    this.fitId,
    this.userFitId,
    this.genId,
    this.title,
    this.image,
    this.note,
  });

  final String id;
  final DateTime day;

  /// A plan. Once its day has passed the app asks whether it was worn.
  final bool planned;
  final List<String> itemIds;
  final String? fitId;
  final String? userFitId;
  final String? genId;
  final String? title;
  final String? image;
  final String? note;

  WearEntry copyWith({bool? planned, String? image, String? title}) =>
      WearEntry(
        id: id,
        day: day,
        planned: planned ?? this.planned,
        itemIds: itemIds,
        fitId: fitId,
        userFitId: userFitId,
        genId: genId,
        title: title ?? this.title,
        image: image ?? this.image,
        note: note,
      );

  /// Reads the calendar's own names and the ones the first version of the
  /// endpoint sent (`worn_date`, `is_planned`). Null without a day.
  static WearEntry? fromJson(Map<String, dynamic> json) {
    Object? pick(String a, String b, String c) => json[a] ?? json[b] ?? json[c];
    final day = DateTime.tryParse(
      '${pick('wornOn', 'wornDate', 'worn_date') ?? ''}',
    );
    if (day == null || json['id'] == null) return null;
    return WearEntry(
      id: '${json['id']}',
      day: dayOf(day),
      planned: pick('planned', 'isPlanned', 'is_planned') == true,
      itemIds: [
        for (final i
            in (pick('itemIds', 'item_ids', 'items') as List?) ?? const [])
          if (i is String) i,
      ],
      fitId: pick('fitId', 'fit_id', '') as String?,
      userFitId: pick('userFitId', 'user_fit_id', '') as String?,
      genId: pick('genId', 'gen_id', '') as String?,
      title: json['title'] as String?,
      image: json['image'] as String?,
      note: json['note'] as String?,
    );
  }
}

/// What to put on a day: one of a feed fit, a Studio fit, a picture of the
/// user, or loose pieces.
class WearDraft {
  const WearDraft({
    this.itemIds = const [],
    this.fitId,
    this.userFitId,
    this.genId,
    this.title,
    this.image,
    this.note,
  });
  final List<String> itemIds;
  final String? fitId;
  final String? userFitId;
  final String? genId;
  final String? note;

  /// Shown until the server answers; never sent.
  final String? title;
  final String? image;

  bool get isEmpty =>
      itemIds.isEmpty && fitId == null && userFitId == null && genId == null;

  Map<String, dynamic> toJson() => {
    if (itemIds.isNotEmpty) 'itemIds': itemIds,
    'fitId': ?fitId,
    'userFitId': ?userFitId,
    'genId': ?genId,
    'note': ?note,
  };
}
