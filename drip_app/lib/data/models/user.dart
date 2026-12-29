import 'package:flutter/painting.dart';

/// Where the signed-in user stands with someone (`followStatus`).
enum FollowStatus {
  none,

  /// Asked to follow a private account; its owner hasn't answered yet.
  pending,
  accepted;

  static FollowStatus parse(Object? v) => switch (v) {
    'accepted' => accepted,
    'pending' => pending,
    _ => none,
  };
}

/// One aesthetic in someone's fits, and how much of them it is (0–1).
class StyleShare {
  const StyleShare(this.id, this.label, [this.share = 0]);
  final String id;
  final String label;
  final double share;

  static List<StyleShare> listFrom(Object? json) => [
    for (final a in (json as List?) ?? const [])
      if (a is Map && a['id'] != null)
        StyleShare(
          '${a['id']}',
          '${a['label'] ?? a['id']}',
          (a['share'] as num?)?.toDouble() ?? 0,
        ),
  ];
}

/// Someone on Drip: the signed-in user, a creator, or a row in a followers
/// list (`GET /users/:username`, `GET /me/followers`…).
class DripUser {
  const DripUser({
    required this.id,
    required this.name,
    required this.handle,
    required this.avatar,
    this.bio = '',
    this.tagline = '',
    this.badge = '',
    this.followers = 0,
    this.following = 0,
    this.styleScore = 0,
    this.styleDna = const [],
    this.palette = const [],
    this.isPrivate = false,
    this.location = '',
    this.aesthetics = const [],
    this.fitsCount = 0,
    this.rank,
    this.likesTotal = 0,
    this.wishlistCount,
    this.followStatus = FollowStatus.none,
    this.isMe = false,
    this.canViewFits = true,
  });

  final String id;
  final String name;

  /// Handle without the leading `@`.
  final String handle;
  final String avatar;
  final String bio;

  /// Short descriptor shown on list rows.
  final String tagline;
  final String badge;
  final int followers;
  final int following;

  /// The drip score: likes on their published fits, recent ones counting more.
  final int styleScore;
  final List<String> styleDna;
  final List<Color> palette;
  final bool isPrivate;
  final String location;

  /// Their style in one to three words, strongest first.
  final List<StyleShare> aesthetics;
  final int fitsCount;

  /// Place among everyone with a score, 1 = highest. Null without a score.
  final int? rank;
  final int likesTotal;

  /// Null when their wishlist isn't visible to the caller (or the server is
  /// too old to say).
  final int? wishlistCount;
  final FollowStatus followStatus;
  final bool isMe;

  /// False for a private account the caller doesn't follow.
  final bool canViewFits;

  String get at => '@$handle';
  bool get isFollowing => followStatus == FollowStatus.accepted;

  /// "Mostly streetwear, some techwear": the aesthetics as a person would say
  /// them. Empty when there's nothing to go on yet.
  String get styleLine {
    final names = [
      for (final a in aesthetics.take(3))
        // "Y2K" stays a name; "Streetwear" reads better as a word.
        a.label.contains(RegExp(r'\d')) ? a.label : a.label.toLowerCase(),
    ];
    if (names.isEmpty) return '';
    if (names.length == 1) return _cap(names.first);
    final lead = aesthetics.first.share;
    final rest = names.sublist(1);
    final tail = rest.length == 1 ? rest.first : '${rest[0]} and ${rest[1]}';
    return lead >= 0.5
        ? 'Mostly ${names.first}, some $tail'
        : _cap(
            names.length == 2
                ? '${names[0]} and ${names[1]}'
                : '${names[0]}, ${names[1]} and ${names[2]}',
          );
  }

  static String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  DripUser copyWith({
    String? name,
    String? handle,
    String? bio,
    String? avatar,
    int? followers,
    FollowStatus? followStatus,
    bool? canViewFits,
  }) => DripUser(
    id: id,
    name: name ?? this.name,
    handle: handle ?? this.handle,
    avatar: avatar ?? this.avatar,
    bio: bio ?? this.bio,
    tagline: tagline,
    badge: badge,
    followers: followers ?? this.followers,
    following: following,
    styleScore: styleScore,
    styleDna: styleDna,
    palette: palette,
    isPrivate: isPrivate,
    location: location,
    aesthetics: aesthetics,
    fitsCount: fitsCount,
    rank: rank,
    likesTotal: likesTotal,
    wishlistCount: wishlistCount,
    followStatus: followStatus ?? this.followStatus,
    isMe: isMe,
    canViewFits: canViewFits ?? this.canViewFits,
  );

  /// `["#1C2335", …]` → colours, skipping anything that isn't one.
  static List<Color> coloursFrom(Object? json) => [
    for (final h in (json as List?) ?? const [])
      if (int.tryParse('$h'.replaceFirst('#', ''), radix: 16) case final int v
          when '$h'.replaceFirst('#', '').length == 6)
        Color(0xFF000000 | v),
  ];

  /// A profile (`GET /users/:username`) or a list row.
  factory DripUser.fromJson(Map<String, dynamic> json) {
    final handle = json['username'] as String? ?? '';
    final name = (json['displayName'] as String?)?.trim() ?? '';
    int n(String k) => (json[k] as num?)?.round() ?? 0;
    return DripUser(
      id: json['id'] as String? ?? handle,
      name: name.isEmpty ? handle : name,
      handle: handle,
      avatar: json['avatarUrl'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      followers: n('followers'),
      following: n('following'),
      styleScore: n('score'),
      rank: (json['rank'] as num?)?.toInt(),
      likesTotal: n('likesTotal'),
      fitsCount: n('fitsCount'),
      isPrivate: json['isPrivate'] as bool? ?? false,
      isMe: json['isMe'] as bool? ?? false,
      canViewFits: json['canViewFits'] as bool? ?? true,
      wishlistCount: (json['wishlistCount'] as num?)?.toInt(),
      aesthetics: StyleShare.listFrom(json['aesthetics']),
      palette: coloursFrom(json['palette']),
      followStatus: json['followStatus'] != null
          ? FollowStatus.parse(json['followStatus'])
          : json['isFollowing'] == true
          ? FollowStatus.accepted
          : FollowStatus.none,
    );
  }
}
