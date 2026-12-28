import 'package:url_launcher/url_launcher.dart';

/// Opens a shop link in the store's own app when it's installed (that's where
/// the user is signed in), else in the browser. [merchant] is a
/// `GET /meta.shoppingApps` id. False when nothing could open it.
Future<bool> openShopLink(String url, {String? merchant}) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) return false;
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
