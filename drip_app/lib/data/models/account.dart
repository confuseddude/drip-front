import 'dart:ui' show Color;

import 'tryon.dart';
import 'user.dart';

/// The caller's backend profile (`GET /me`): onboarding picks, Gen credits,
/// and the public profile the user sets (username, display name, profile
/// photo). Until they set one, the profile falls back to the Google account
/// (`AuthUser`). Photos given for try-ons are private to the user and shown
/// through [model]; Selfie Coordinator shots stay on the device
/// (`LocalSelfie`).
class Account {
  const Account({
    required this.id,
    this.onboardingPrefs = const {},
    this.skinTone,
    this.styleTags = const [],
    this.genCreditsRemaining = 0,
    this.avatarUrls = const [],
    this.username,
    this.displayName,
    this.photoUrl,
    this.isAdmin = false,
    this.createdAt,
    this.planId = 'free',
    this.planName = 'Drip',
    this.tryOns,
    this.genConsentAt,
    this.model = const UserModel(),
    this.wishlistVisibility = 'followers',
    this.isPrivate = false,
    this.bio,
    this.score = 0,
    this.rank,
    this.followers = 0,
    this.following = 0,
    this.fitsCount = 0,
    this.likesTotal = 0,
    this.wishlistCount,
    this.aesthetics = const [],
    this.palette = const [],
  });

  final String id;
  final Map<String, dynamic> onboardingPrefs;
  final String? skinTone;
  final List<String> styleTags;
  final int genCreditsRemaining;

  /// Gen selfies an older build uploaded (1-hour signed URLs). The API no
  /// longer collects or returns them; kept so old responses still parse.
  final List<String> avatarUrls;

  /// The handle the user picked (`a–z 0–9 . _`, 3–24), without the `@`.
  final String? username;
  final String? displayName;

  /// The profile picture (public URL).
  final String? photoUrl;

  /// May review imported products (`/admin/review`).
  final bool isAdmin;
  final DateTime? createdAt;

  /// `free | pro | max`; the name is the server's.
  final String planId;
  final String planName;
  final TryOnAllowance? tryOns;
  final DateTime? genConsentAt;
  final UserModel model;

  /// Who sees their wishlist: `everyone | followers | private`.
  final String wishlistVisibility;

  /// Only accepted followers see their fits.
  final bool isPrivate;
  final String? bio;
  final num score;
  final int? rank;
  final int followers;
  final int following;
  final int fitsCount;
  final int likesTotal;
  final int? wishlistCount;

  /// The user's style and colours as their fits show it (server-computed).
  final List<StyleShare> aesthetics;
  final List<Color> palette;

  bool get hasConsented => genConsentAt != null;

  bool get hasAvatar => avatarUrls.isNotEmpty;

  Account copyWith({
    Map<String, dynamic>? onboardingPrefs,
    List<String>? styleTags,
    String? skinTone,
    String? username,
    String? displayName,
    String? photoUrl,
    String? wishlistVisibility,
    bool? isPrivate,
    bool clearPhoto = false,
  }) => Account(
    id: id,
    onboardingPrefs: onboardingPrefs ?? this.onboardingPrefs,
    skinTone: skinTone ?? this.skinTone,
    styleTags: styleTags ?? this.styleTags,
    genCreditsRemaining: genCreditsRemaining,
    avatarUrls: avatarUrls,
    username: username ?? this.username,
    displayName: displayName ?? this.displayName,
    photoUrl: clearPhoto ? null : photoUrl ?? this.photoUrl,
    isAdmin: isAdmin,
    createdAt: createdAt,
    planId: planId,
    planName: planName,
    tryOns: tryOns,
    genConsentAt: genConsentAt,
    model: model,
    wishlistVisibility: wishlistVisibility ?? this.wishlistVisibility,
    isPrivate: isPrivate ?? this.isPrivate,
    bio: bio,
    score: score,
    rank: rank,
    followers: followers,
    following: following,
    fitsCount: fitsCount,
    likesTotal: likesTotal,
    wishlistCount: wishlistCount,
    aesthetics: aesthetics,
    palette: palette,
  );

  factory Account.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map?)?.cast<String, dynamic>() ?? const {};
    return Account(
      id: user['id'] as String? ?? '',
      onboardingPrefs:
          (user['onboarding_prefs'] as Map?)?.cast<String, dynamic>() ??
          const {},
      skinTone: user['skin_tone'] as String?,
      styleTags: [
        for (final t in (user['style_tags'] as List?) ?? const []) '$t',
      ],
      genCreditsRemaining: (json['genCreditsRemaining'] as num?)?.toInt() ?? 0,
      avatarUrls: [
        for (final u in (json['avatarUrls'] as List?) ?? const []) '$u',
      ],
      username: json['username'] as String? ?? user['username'] as String?,
      displayName:
          json['displayName'] as String? ?? user['display_name'] as String?,
      photoUrl: (json['profilePhotoUrl'] ?? json['photoUrl']) as String?,
      isAdmin: json['isAdmin'] as bool? ?? false,
      createdAt: DateTime.tryParse(user['created_at'] as String? ?? ''),
      planId: (json['plan'] as Map?)?['id'] as String? ?? 'free',
      planName: (json['plan'] as Map?)?['name'] as String? ?? 'Drip',
      tryOns: TryOnAllowance.fromJson(json['tryOns']),
      genConsentAt: DateTime.tryParse(json['genConsentAt'] as String? ?? ''),
      model: UserModel.fromJson(json['model']),
      wishlistVisibility: json['wishlistVisibility'] as String? ?? 'followers',
      isPrivate: json['isPrivate'] as bool? ?? false,
      bio: json['bio'] as String?,
      score: json['score'] as num? ?? 0,
      rank: (json['rank'] as num?)?.toInt(),
      followers: (json['followers'] as num?)?.toInt() ?? 0,
      following: (json['following'] as num?)?.toInt() ?? 0,
      fitsCount: (json['fitsCount'] as num?)?.toInt() ?? 0,
      likesTotal: (json['likesTotal'] as num?)?.toInt() ?? 0,
      wishlistCount: (json['wishlistCount'] as num?)?.toInt(),
      aesthetics: StyleShare.listFrom(json['aesthetics']),
      palette: DripUser.coloursFrom(json['palette']),
    );
  }
}

/// `GET /me/username-available`.
class UsernameCheck {
  const UsernameCheck(this.username, {required this.available, this.reason});
  final String username;
  final bool available;
  final String? reason;
}
