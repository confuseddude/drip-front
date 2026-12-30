import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/account.dart';
import '../../data/providers.dart';
import '../../data/repositories/auth_repository.dart';
import '../onboarding/local_selfie.dart';
import '../onboarding/onboarding_data.dart';

class SessionState {
  const SessionState({
    required this.signedIn,
    required this.onboarded,
    this.user,
  });
  final bool signedIn;
  final bool onboarded;

  /// The Google identity, while signed in.
  final AuthUser? user;

  SessionState copyWith({bool? signedIn, bool? onboarded, AuthUser? user}) =>
      SessionState(
        signedIn: signedIn ?? this.signedIn,
        onboarded: onboarded ?? this.onboarded,
        user: user ?? this.user,
      );
}

/// The signed-in state, driven by the Supabase session (Google sign-in).
///
/// Onboarding picks can be made before signing in: they're kept on the device
/// and sent with `PATCH /me` once a session exists. The first authenticated
/// request creates the user's row on the backend, so there's no sign-up call.
class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() {
    final auth = ref.watch(authRepositoryProvider);
    final store = ref.watch(localStoreProvider);
    final sub = auth.changes.listen(_onAuthChanged);
    ref.onDispose(sub.cancel);
    final signedIn = auth.isSignedIn;
    // Picks that didn't reach the account last time (offline at sign-in):
    // try again now rather than waiting for the next sign-in.
    if (signedIn && store.prefsPending) {
      Future.microtask(_afterSignIn);
    }
    return SessionState(
      signedIn: signedIn,
      onboarded: signedIn && store.onboarded,
      user: auth.currentUser,
    );
  }

  void _onAuthChanged(AuthUser? user) {
    final signedIn = user != null;
    final wasSignedIn = state.signedIn;
    if (!signedIn) {
      if (wasSignedIn) {
        state = const SessionState(signedIn: false, onboarded: false);
      }
      return;
    }
    // Before the state changes: the router moves on at once, and `/start`
    // has to know there's something to wait for.
    if (!wasSignedIn) {
      ref.read(picksSyncProvider.notifier).set(PicksSync.syncing);
    }
    state = SessionState(signedIn: true, onboarded: true, user: user);
    if (!wasSignedIn) unawaited(_afterSignIn());
  }

  /// Opens Google's sign-in. The session arrives later through the deep link.
  Future<void> signInWithGoogle() =>
      ref.read(authRepositoryProvider).signInWithGoogle();

  /// Whether [prefs] hold an onboarding (not just a quiz or a colour season).
  static bool _hasPicks(Map<String, dynamic> prefs) =>
      prefs['gender'] != null ||
      [
        'moods',
        'styles',
        'colours',
        'palette',
        'genres',
      ].any((k) => (prefs[k] as List?)?.isNotEmpty ?? false);

  /// First moments of a session: reconcile this device's picks with the
  /// account's.
  ///
  /// The account is the source of truth. If it already holds picks (a
  /// returning user, even one who just answered a few questions again), they
  /// are kept until the user says otherwise ([resolvePicks]). An account with
  /// none takes the ones made here, and the rest of onboarding follows.
  Future<void> _afterSignIn() async {
    final store = ref.read(localStoreProvider);
    final accounts = ref.read(accountRepositoryProvider);
    final sync = ref.read(picksSyncProvider.notifier);
    sync.set(PicksSync.syncing);
    await store.setOnboarded(true);
    final pending = store.prefsPending;
    try {
      final me = await accounts.me();
      final known = _hasPicks(me.onboardingPrefs);
      if (pending && (!known || store.picksOwner == me.id)) {
        // A new account, or this device's own picks that didn't get through
        // last time.
        await _push(me);
        sync.set(PicksSync.saved);
      } else if (pending) {
        sync.set(PicksSync.conflict);
      } else if (known) {
        await ref
            .read(onboardingProvider.notifier)
            .restore(me.onboardingPrefs, skinTone: me.skinTone);
        await store.setPicksOwner(me.id);
        await store.setFirstRunPending(false);
        sync.set(PicksSync.idle);
      } else {
        // Signed in first, answered nothing yet: a new user.
        await store.setFirstRunPending(true);
        sync.set(PicksSync.idle);
      }
    } catch (e) {
      // Not fatal: picks stay pending and are retried at the next launch.
      // Nothing is written without first reading the account, so a retry
      // can't overwrite either.
      debugPrint('[session] syncing onboarding picks failed: $e');
      sync.set(pending ? PicksSync.failed : PicksSync.idle);
    }
    ref.invalidate(accountProvider);
  }

  /// `PATCH /me` with this device's picks, merged into what [me] holds (PATCH
  /// replaces the whole object, and the quiz lives there too).
  Future<void> _push(Account me) async {
    final store = ref.read(localStoreProvider);
    final picks = ref.read(onboardingProvider);
    final prefs = picks.mergedInto(me.onboardingPrefs);
    // The season can also be picked in Colour Theory, straight on the
    // account: only a skin tone answered here replaces it.
    final season = me.onboardingPrefs['colourSeason'];
    if (season != null && !store.touchedFields.contains('colourSeason')) {
      prefs['colourSeason'] = season;
    }
    await ref
        .read(accountRepositoryProvider)
        .updateProfile(
          onboardingPrefs: prefs,
          // Scroll ranking prefers fits whose style tags overlap these.
          styleTags: picks.styleTags,
          skinTone: picks.skinTone,
        );
    await store.setPrefsPending(false);
    await store.setTouchedFields(const {});
    await store.setPicksOwner(me.id);
  }

  /// A returning user's answer to "update your Drip with these picks?".
  ///
  /// [update]: only the fields changed in this run replace the saved ones;
  /// everything else on the account (and its Colour Theory season) stays.
  /// Otherwise the saved Drip wins and this device takes it.
  Future<void> resolvePicks({required bool update}) async {
    final store = ref.read(localStoreProvider);
    final accounts = ref.read(accountRepositoryProvider);
    final onboarding = ref.read(onboardingProvider.notifier);
    final me = await accounts.me();
    if (update) {
      final mine = ref.read(onboardingProvider).toPrefs();
      final merged = {
        ...me.onboardingPrefs,
        for (final f in onboarding.touched)
          if (mine.containsKey(f)) f: mine[f],
        // A custom colour only means something with its definition.
        if (onboarding.touched.contains('colours'))
          'customColours': mine['customColours'],
      };
      final next = OnboardingState.fromPrefs(merged);
      merged['styles'] = next.styleTags;
      await accounts.updateProfile(
        onboardingPrefs: merged,
        styleTags: next.styleTags,
      );
      await onboarding.restore(merged, skinTone: me.skinTone);
    } else {
      await onboarding.restore(me.onboardingPrefs, skinTone: me.skinTone);
    }
    await store.setPrefsPending(false);
    await store.setFirstRunPending(false);
    await store.setPicksOwner(me.id);
    ref.read(picksSyncProvider.notifier).set(PicksSync.idle);
    ref.invalidate(accountProvider);
  }

  /// The first answers are in, sign-in comes next: they wait on the device
  /// for the account, and the rest of onboarding opens once there is one.
  Future<void> holdPicks() async {
    final store = ref.read(localStoreProvider);
    await ref.read(onboardingProvider.notifier).saveAll();
    await store.setPrefsPending(true);
    await store.setFirstRunPending(true);
  }

  /// Saves the picks to the account, merged into what it already holds, so
  /// other things kept there (the quiz) survive.
  Future<void> savePicks() async {
    final store = ref.read(localStoreProvider);
    await ref.read(onboardingProvider.notifier).saveAll();
    try {
      final me = await ref.read(accountRepositoryProvider).me();
      if (store.prefsPending &&
          store.picksOwner != me.id &&
          _hasPicks(me.onboardingPrefs)) {
        // The account couldn't be read at sign-in, and it turns out to be a
        // returning user's: ask, as we would have then.
        ref.read(picksSyncProvider.notifier).set(PicksSync.conflict);
        throw StateError('these picks clash with saved ones');
      }
      await _push(me);
    } catch (_) {
      // Kept on the device: the next launch sends them.
      await store.setPrefsPending(true);
      rethrow;
    }
    ref.invalidate(accountProvider);
  }

  /// The end of onboarding: never shown again on this account.
  Future<void> finishOnboarding() =>
      ref.read(localStoreProvider).setFirstRunPending(false);

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).signOut();
    // Selfies only ever lived on this device: they go too.
    await ref.read(selfieGalleryProvider.notifier).deleteAll();
    await ref.read(localStoreProvider).clearAccount();
    state = const SessionState(signedIn: false, onboarded: false);
  }

  /// Deletes the account on the backend (irreversible), then signs out.
  Future<void> deleteAccount() async {
    await ref.read(accountRepositoryProvider).deleteAccount();
    await logout();
  }
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

/// Where this device's onboarding picks stand against the account's, after
/// a sign-in.
enum PicksSync {
  /// Nothing to reconcile.
  idle,

  /// Reading (and maybe writing) the account.
  syncing,

  /// A new account took the picks made in onboarding.
  saved,

  /// The account already had picks and onboarding made new ones: the user
  /// chooses (update with what they changed, or keep what's saved).
  conflict,

  /// Couldn't reach the account; the picks wait on the device.
  failed,
}

class PicksSyncController extends Notifier<PicksSync> {
  @override
  PicksSync build() => PicksSync.idle;

  void set(PicksSync v) => state = v;
}

final picksSyncProvider = NotifierProvider<PicksSyncController, PicksSync>(
  PicksSyncController.new,
);

class CustomColour {
  const CustomColour(this.id, this.name, this.hex);
  final String id;
  final String name;
  final int hex;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'hex': hex};
}

/// What the user wears, by size. Every part is optional.
class Sizes {
  const Sizes({
    this.top,
    this.waistIn,
    this.shoe,
    this.shoulderCm,
    this.heightCm,
  });

  /// XS … 3XL.
  final String? top;

  /// Trouser waist in inches.
  final int? waistIn;

  /// UK/India shoe size.
  final int? shoe;
  final int? shoulderCm;
  final int? heightCm;

  bool get isEmpty =>
      top == null &&
      waistIn == null &&
      shoe == null &&
      shoulderCm == null &&
      heightCm == null;

  Map<String, dynamic> toJson() => {
    'top': ?top,
    if (waistIn != null) ...{'bottom': '$waistIn', 'waistIn': waistIn},
    if (shoe != null) 'shoe': 'UK $shoe',
    'shoulderCm': ?shoulderCm,
    'heightCm': ?heightCm,
  };

  factory Sizes.fromJson(Object? json) {
    if (json is! Map) return const Sizes();
    int? whole(Object? v) => v is num
        ? v.round()
        : int.tryParse('${v ?? ''}'.replaceAll(RegExp('[^0-9]'), ''));
    return Sizes(
      top: json['top'] as String?,
      waistIn: whole(json['waistIn'] ?? json['bottom']),
      shoe: whole(json['shoe']),
      shoulderCm: whole(json['shoulderCm']),
      heightCm: whole(json['heightCm']),
    );
  }

  /// A size tapped again is cleared, so nothing is a trap.
  Sizes withTop(String v) => _with(top: () => top == v ? null : v);
  Sizes withWaist(int v) => _with(waistIn: () => waistIn == v ? null : v);
  Sizes withShoe(int v) => _with(shoe: () => shoe == v ? null : v);
  Sizes withShoulder(int? v) => _with(shoulderCm: () => v);
  Sizes withHeight(int? v) => _with(heightCm: () => v);

  Sizes _with({
    String? Function()? top,
    int? Function()? waistIn,
    int? Function()? shoe,
    int? Function()? shoulderCm,
    int? Function()? heightCm,
  }) => Sizes(
    top: top == null ? this.top : top(),
    waistIn: waistIn == null ? this.waistIn : waistIn(),
    shoe: shoe == null ? this.shoe : shoe(),
    shoulderCm: shoulderCm == null ? this.shoulderCm : shoulderCm(),
    heightCm: heightCm == null ? this.heightCm : heightCm(),
  );
}

/// Everything the user told us about how they dress. Kept on the device until
/// sign-in, then sent to the account as `onboardingPrefs` (and `skinTone`).
class OnboardingState {
  const OnboardingState({
    this.moodIds = const {},
    this.paletteIds = const {},
    this.avoidIds = const {},
    this.genres = const {},
    this.clothes = const {},
    this.accessories = const {},
    this.brands = const {},
    this.shoppingApps = const {},
    this.fit = 'regular',
    this.budget = 2500,
    this.budgetSet = false,
    this.name = '',
    this.customColours = const [],
    this.gender,
    this.occasions = const {},
    this.sizes = const Sizes(),
    this.skinTone,
    this.undertone,
    this.colourSeason,
  });

  /// Styles the feed knows as moods (y2k, streetwear, minimal…).
  final Set<String> moodIds;

  /// Colours they reach for, and ones they'd never wear: ids from
  /// `OnboardingData.colours`, or a custom colour's.
  final Set<String> paletteIds;
  final Set<String> avoidIds;

  /// Styles that aren't moods (Athleisure, Desi fusion, and more from older
  /// versions of this flow).
  final Set<String> genres;
  final Set<String> clothes;
  final Set<String> accessories;

  /// Brand names, as on the clothes ("Urban Monkey").
  final Set<String> brands;

  /// Store apps they have (`GET /meta.shoppingApps` ids).
  final Set<String> shoppingApps;
  final String fit;

  /// Usual spend on one piece, in rupees. A guess until [budgetSet].
  final int budget;
  final bool budgetSet;

  /// Only from older versions of this flow; the name is Google's now.
  final String name;
  final List<CustomColour> customColours;

  /// Whose clothes lead the feed: 'male', 'female' or 'unspecified' (the
  /// user's own pick, never inferred), or null before it's asked.
  final String? gender;

  /// Occasion ids (see `Occasions`): what the user dresses for most.
  final Set<String> occasions;
  final Sizes sizes;

  /// `monk-1` … `monk-10` (`OnboardingData.skinTones`), or null.
  final String? skinTone;

  /// `warm`, `cool` or `neutral`, or null.
  final String? undertone;

  /// A `GET /colour/seasons` id: worked out from the two above, or picked in
  /// Colour Theory.
  final String? colourSeason;

  OnboardingState copyWith({
    Set<String>? moodIds,
    Set<String>? paletteIds,
    Set<String>? avoidIds,
    Set<String>? genres,
    Set<String>? clothes,
    Set<String>? accessories,
    Set<String>? brands,
    Set<String>? shoppingApps,
    String? fit,
    int? budget,
    bool? budgetSet,
    String? name,
    List<CustomColour>? customColours,
    String? gender,
    Set<String>? occasions,
    Sizes? sizes,
    String? skinTone,
    String? undertone,
    String? colourSeason,
  }) => OnboardingState(
    moodIds: moodIds ?? this.moodIds,
    paletteIds: paletteIds ?? this.paletteIds,
    avoidIds: avoidIds ?? this.avoidIds,
    genres: genres ?? this.genres,
    clothes: clothes ?? this.clothes,
    accessories: accessories ?? this.accessories,
    brands: brands ?? this.brands,
    shoppingApps: shoppingApps ?? this.shoppingApps,
    fit: fit ?? this.fit,
    budget: budget ?? this.budget,
    budgetSet: budgetSet ?? this.budgetSet,
    name: name ?? this.name,
    customColours: customColours ?? this.customColours,
    gender: gender ?? this.gender,
    occasions: occasions ?? this.occasions,
    sizes: sizes ?? this.sizes,
    skinTone: skinTone ?? this.skinTone,
    undertone: undertone ?? this.undertone,
    colourSeason: colourSeason ?? this.colourSeason,
  );

  /// The wire shape (`PATCH /me { onboardingPrefs }`). `skinTone` isn't in
  /// it: that's a field of its own.
  Map<String, dynamic> toPrefs() => {
    'moods': moodIds.toList(),
    'styles': styleTags,
    'colours': paletteIds.toList(),
    'avoidColours': avoidIds.toList(),
    'customColours': [for (final c in customColours) c.toJson()],
    'genres': genres.toList(),
    'clothes': clothes.toList(),
    'accessories': accessories.toList(),
    'brands': brands.toList(),
    'shoppingApps': shoppingApps.toList(),
    'fit': fit,
    if (budgetSet) 'budget': budget,
    if (name.isNotEmpty) 'name': name,
    'gender': ?gender,
    'occasions': occasions.toList(),
    'sizes': sizes.toJson(),
    'undertone': ?undertone,
    'colourSeason': ?colourSeason,
  };

  /// Which side of the shop loose pieces come from: `men`, `women`, or null
  /// for both.
  String? get shopsFor => switch (gender) {
    'male' => 'men',
    'female' => 'women',
    _ => null,
  };

  Map<String, dynamic> mergedInto(Map<String, dynamic> saved) => {
    ...saved,
    ...toPrefs(),
  };

  /// Style tags the feed ranks on: moods first, then the rest (API max 20).
  List<String> get styleTags => [
    ...moodIds,
    for (final g in genres)
      g.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
  ].take(20).toList();

  factory OnboardingState.fromPrefs(
    Map<String, dynamic> m, {
    String? skinTone,
  }) {
    Set<String> set(Object? v) => {
      for (final x in (v as List?) ?? const []) '$x',
    };
    return OnboardingState(
      moodIds: set(m['moods']),
      // Older accounts stored the colour picks under "palette".
      paletteIds: set(m['colours'] ?? m['palette']),
      avoidIds: set(m['avoidColours']),
      genres: set(m['genres']),
      clothes: set(m['clothes']),
      accessories: set(m['accessories']),
      brands: set(m['brands']),
      shoppingApps: set(m['shoppingApps']),
      fit: m['fit'] as String? ?? 'regular',
      budget: (m['budget'] as num?)?.toInt() ?? 2500,
      budgetSet: m['budget'] is num,
      name: m['name'] as String? ?? '',
      gender: m['gender'] as String?,
      occasions: set(m['occasions']),
      sizes: Sizes.fromJson(m['sizes']),
      skinTone: skinTone ?? m['skinTone'] as String?,
      undertone: m['undertone'] as String?,
      colourSeason: m['colourSeason'] as String?,
      customColours: [
        for (final c in (m['customColours'] as List?) ?? const [])
          if (c is Map)
            CustomColour(
              '${c['id']}',
              '${c['name']}',
              (c['hex'] as num?)?.toInt() ?? 0xFFE8DFC8,
            ),
      ],
    );
  }
}

/// Onboarding picks, saved on the device as they're made.
class OnboardingController extends Notifier<OnboardingState> {
  @override
  OnboardingState build() {
    final store = ref.watch(localStoreProvider);
    final json = store.flowJson;
    if (json != null) {
      try {
        return OnboardingState.fromPrefs(
          (jsonDecode(json) as Map).cast<String, dynamic>(),
        );
      } catch (_) {
        // Corrupt: start over.
      }
    }
    return OnboardingState(
      moodIds: store.moodIds ?? const {},
      paletteIds: store.paletteIds ?? const {},
    );
  }

  static String _json(OnboardingState s) =>
      jsonEncode({...s.toPrefs(), 'skinTone': ?s.skinTone});

  void _touch(String field) {
    final store = ref.read(localStoreProvider);
    if (store.touchedFields.contains(field)) return;
    unawaited(store.setTouchedFields({...store.touchedFields, field}));
  }

  void _set(OnboardingState next, [String? field]) {
    state = next;
    final store = ref.read(localStoreProvider);
    unawaited(store.setFlowJson(_json(next)));
    if (field != null) _touch(field);
  }

  /// The prefs fields the user changed since the device last matched the
  /// account (a returning user updating their Drip changes only these).
  Set<String> get touched => ref.read(localStoreProvider).touchedFields;

  Set<String> _toggled(Set<String> from, String id) =>
      from.contains(id) ? ({...from}..remove(id)) : {...from, id};

  void toggleMood(String id) =>
      _set(state.copyWith(moodIds: _toggled(state.moodIds, id)), 'moods');
  void setMoods(Set<String> ids) => _set(state.copyWith(moodIds: ids), 'moods');

  /// One tap loves a colour, the next bans it, a third lets it go.
  void cycleColour(String id) {
    final loved = state.paletteIds.contains(id);
    final banned = state.avoidIds.contains(id);
    _set(
      state.copyWith(
        paletteIds: loved || banned
            ? ({...state.paletteIds}..remove(id))
            : {...state.paletteIds, id},
        avoidIds: loved
            ? {...state.avoidIds, id}
            : ({...state.avoidIds}..remove(id)),
      ),
      'colours',
    );
    _touch('avoidColours');
  }

  void toggleGenre(String g) =>
      _set(state.copyWith(genres: _toggled(state.genres, g)), 'genres');
  void toggleCloth(String c) =>
      _set(state.copyWith(clothes: _toggled(state.clothes, c)), 'clothes');
  void toggleAccessory(String a) => _set(
    state.copyWith(accessories: _toggled(state.accessories, a)),
    'accessories',
  );
  void toggleBrand(String b) =>
      _set(state.copyWith(brands: _toggled(state.brands, b)), 'brands');
  void toggleOccasion(String id) => _set(
    state.copyWith(occasions: _toggled(state.occasions, id)),
    'occasions',
  );
  void setGender(String v) => _set(state.copyWith(gender: v), 'gender');
  void setFit(String id) => _set(state.copyWith(fit: id), 'fit');
  void setBudget(int v) =>
      _set(state.copyWith(budget: v, budgetSet: true), 'budget');
  void setSizes(Sizes v) => _set(state.copyWith(sizes: v), 'sizes');
  void toggleShoppingApp(String id) => _set(
    state.copyWith(shoppingApps: _toggled(state.shoppingApps, id)),
    'shoppingApps',
  );

  /// Ticks the store apps found on the phone, unless the user already said
  /// which they have.
  void suggestShoppingApps(Set<String> ids) {
    if (ids.isEmpty || touched.contains('shoppingApps')) return;
    if (state.shoppingApps.isNotEmpty) return;
    _set(state.copyWith(shoppingApps: ids), 'shoppingApps');
  }

  /// Skin tone and undertone, and the colour season they point to (what the
  /// feed ranks on).
  void setSkin({String? tone, String? undertone}) {
    final next = state.copyWith(skinTone: tone, undertone: undertone);
    _set(
      next.copyWith(
        colourSeason: OnboardingData.seasonFor(next.skinTone, next.undertone),
      ),
      'undertone',
    );
    _touch('colourSeason');
  }

  void removeCustomColour(String id) => _set(
    state.copyWith(
      customColours: [
        for (final c in state.customColours)
          if (c.id != id) c,
      ],
      paletteIds: {...state.paletteIds}..remove(id),
    ),
    'colours',
  );

  Future<void> saveMoods() =>
      ref.read(localStoreProvider).setMoodIds(state.moodIds);
  Future<void> savePalette() =>
      ref.read(localStoreProvider).setPaletteIds(state.paletteIds);

  Future<void> saveAll() async {
    await saveMoods();
    await savePalette();
    await ref.read(localStoreProvider).setFlowJson(_json(state));
  }

  /// Replaces everything with the account's saved picks (returning user).
  /// The device now matches the account, so nothing counts as changed.
  Future<void> restore(Map<String, dynamic> prefs, {String? skinTone}) async {
    state = OnboardingState.fromPrefs(prefs, skinTone: skinTone);
    await saveAll();
    await ref.read(localStoreProvider).setTouchedFields(const {});
  }
}

final onboardingProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );
