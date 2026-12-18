/// Maps godelivery.com.np links (opened through Android App Links / iOS
/// Universal Links) to this app's screens. The web serves the matching
/// /.well-known files; keep the path list there (lib/app-links/config.ts in
/// godelivery-web) in step with this file.
///
/// Returns the app location to go to, or null when [uri] is already an app
/// route. [onCampaignCode] receives a promo code carried by the link.
String? appLocationForWebLink(
  Uri uri, {
  required void Function(String code) onCampaignCode,
}) {
  final campaign =
      uri.queryParameters['campaign'] ?? uri.queryParameters['code'];
  if (campaign != null && campaign.trim().isNotEmpty) {
    onCampaignCode(campaign.trim());
  }
  final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  final path = '/${segs.join('/')}';
  final hadCampaign = campaign != null;

  String? target;
  switch (segs.isEmpty ? '' : segs.first) {
    case '':
      target = '/welcome';
    case 'login':
    case 'signup':
      target = '/sign-in';
    case 'forgot-password':
    case 'reset-password':
      target = '/sign-in/forgot';
    case 'campaigns':
      target = segs.length > 1 ? '/offers/${segs[1]}' : '/offers';
    case 'track':
      final number =
          uri.queryParameters['number'] ?? (segs.length > 1 ? segs[1] : null);
      target = number != null && number.isNotEmpty
          ? '/track/${Uri.encodeComponent(number)}'
          : '/welcome';
    case 'dashboard':
      // /dashboard/orders/<id> → order detail; everything else → home.
      if (segs.length == 3 && segs[1] == 'orders' && segs[2] != 'incoming') {
        target = '/orders/${segs[2]}';
      } else {
        target = '/home';
      }
    case 'rider':
      if (segs.length == 3 &&
          (segs[1] == 'deliveries' || segs[1] == 'orders')) {
        target = '/rider/orders/${segs[2]}';
      } else if (path == '/rider/notifications') {
        target = null;
      } else {
        target = '/rider';
      }
    case 'admin':
      final known =
          path == '/admin' ||
          path == '/admin/orders/new' ||
          path == '/admin/notifications' ||
          (segs.length == 3 && segs[1] == 'orders');
      target = known ? null : '/admin';
    default:
      target = null;
  }

  if (target == null) {
    // An app route: only rewrite it to drop a ?campaign= we've consumed.
    return hadCampaign ? path : null;
  }
  return target == uri.toString() ? null : target;
}
