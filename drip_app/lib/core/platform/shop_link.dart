import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/tryon.dart';
import '../../data/providers.dart';

/// The stores Drip links to that have an Android app, for when `GET /meta`
/// doesn't list them. Each package was checked against the store's own
/// `/.well-known/assetlinks.json` and its Play Store page (2026-12-28).
///
/// A package added here also needs a `<package>` line under `<queries>` in
/// `AndroidManifest.xml`: Android hides every app not named there.
const knownStoreApps = <ShoppingApp>[
  ShoppingApp(
    id: 'myntra',
    label: 'Myntra',
    androidPackage: 'com.myntra.android',
    domains: ['myntra.com'],
  ),
  ShoppingApp(
    id: 'ajio',
    label: 'AJIO',
    androidPackage: 'com.ril.ajio',
    domains: ['ajio.com'],
  ),
  ShoppingApp(
    id: 'amazon',
    label: 'Amazon',
    androidPackage: 'in.amazon.mShop.android.shopping',
    domains: ['amazon.in'],
  ),
  ShoppingApp(
    id: 'tatacliq',
    label: 'Tata CLiQ',
    androidPackage: 'com.tul.tatacliq',
    domains: ['tatacliq.com'],
  ),
  ShoppingApp(
    id: 'snitch',
    label: 'Snitch',
    androidPackage: 'co.shopney.snitch',
    domains: ['snitch.com', 'snitch.co.in'],
  ),
  ShoppingApp(
    id: 'urban-monkey',
    label: 'Urban Monkey',
    androidPackage: 'com.urbanmonkey',
    domains: ['urbanmonkey.com'],
  ),
  ShoppingApp(
    id: 'powerlook',
    label: 'Powerlook',
    androidPackage: 'com.powerlook.in.android',
    domains: ['powerlook.in'],
  ),
  ShoppingApp(
    id: 'nobero',
    label: 'Nobero',
    androidPackage: 'com.nobero.app',
    domains: ['nobero.com'],
  ),
  ShoppingApp(
    id: 'rare-rabbit',
    label: 'House of Rare',
    androidPackage: 'rarerabbit.android.app',
    domains: ['thehouseofrare.com'],
  ),
  ShoppingApp(
    id: 'the-bear-house',
    label: 'The Bear House',
    androidPackage: 'com.thebearhouse',
    domains: ['thebearhouse.com'],
  ),
  ShoppingApp(
    id: 'xyxx',
    label: 'XYXX',
    androidPackage: 'com.xyxx.crew',
    domains: ['xyxxcrew.com'],
  ),
];

/// Which of the store apps are on this phone, and opening a link inside one.
abstract interface class StoreApps {
  Future<Set<String>> installed(Iterable<String> packages);

  /// False when the app isn't there or won't take the link.
  Future<bool> openIn(String package, Uri url);
}

/// Talks to `MainActivity` over `drip/store_apps`. Android only: iOS would
/// need private URL schemes to look, so there the user just tells us.
class ChannelStoreApps implements StoreApps {
  const ChannelStoreApps();
  static const _channel = MethodChannel('drip/store_apps');

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<Set<String>> installed(Iterable<String> packages) async {
    if (!_supported) return const {};
    try {
      final found = await _channel.invokeListMethod<String>('installed', {
        'packages': packages.toList(),
      });
      return {...?found};
    } on PlatformException {
      return const {};
    } on MissingPluginException {
      return const {};
    }
  }

  @override
  Future<bool> openIn(String package, Uri url) async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>('open', {
            'package': package,
            'url': url.toString(),
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// Replaced in tests.
StoreApps storeApps = const ChannelStoreApps();

/// The store whose own site [uri] is on, or null (a tracking link, or a store
/// without an app).
ShoppingApp? _storeOf(Uri uri) {
  final host = uri.host.toLowerCase();
  for (final s in knownStoreApps) {
    if (s.domains.any((d) => host == d || host.endsWith('.$d'))) return s;
  }
  return null;
}

/// Opens a shop link outside Drip: in the store's own app when it's installed
/// (that's where the user is usually signed in), else in the browser. Never
/// in a web view. The link's own address decides which app that is
/// ([merchant] is only there for callers that know it). False when nothing
/// could open it.
///
/// How it keeps the commission: pieces that earn one carry a Cuelinks
/// tracking link (`linksredirect.com/?…&url=<store page>`), and the visit only
/// counts if that link is really loaded. So a tracking link is never unwrapped
/// and never pushed at the store's app. It goes out as a plain web link: the
/// browser loads it, Cuelinks records the click and redirects to the store,
/// and Android hands that redirect to the store's app when it's installed and
/// verified for its domain (Chrome lists exactly this, "an app opens a URL
/// redirector in Chrome, which does a server redirect to an app link", as a
/// supported flow). It must not name a browser package or use a custom tab:
/// either one keeps the user in the browser through the redirect.
///
/// A link already on the store's own site has nothing to lose, so it goes
/// straight to the app.
Future<bool> openShopLink(String url, {String? merchant}) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return false;
  }
  final package = _storeOf(uri)?.androidPackage;
  if (package != null && await storeApps.openIn(package, uri)) return true;
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// The store apps to ask about: the server's list, else the bundled one.
final shoppingAppOptionsProvider = Provider<List<ShoppingApp>>((ref) {
  final fromServer = ref.watch(metaProvider).value?.shoppingApps ?? const [];
  return fromServer.isEmpty ? knownStoreApps : fromServer;
});

/// Ids of the store apps found on this phone (empty where we can't look).
final installedStoreAppsProvider = FutureProvider<Set<String>>((ref) async {
  final options = ref.watch(shoppingAppOptionsProvider);
  String? package(ShoppingApp a) =>
      a.androidPackage ??
      knownStoreApps.where((k) => k.id == a.id).firstOrNull?.androidPackage;
  final found = await storeApps.installed([
    for (final a in options) ?package(a),
  ]);
  return {
    for (final a in options)
      if (found.contains(package(a))) a.id,
  };
});
