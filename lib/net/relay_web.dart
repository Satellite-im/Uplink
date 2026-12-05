/// The relay's own address for plain HTTP beside its hub: what the app asks of the relay itself (a link preview's page,
/// relay/lib/peek.dart) and what it has the relay pass on to others so they see the relay's address and not this
/// device's (usage events to PostHog, relay/lib/usage_pass.dart; a wallet's questions to a chain,
/// relay/lib/chain_pass.dart; Matt, 2026-12-04: "Close the three leaks").
library;

/// The header a relay's passed-on answer carries, naming what passed it on (relay/lib/pass_on.dart, passHeader): a
/// relay from before answers a plain request it has no route for with 200 and its own name, which this tells apart.
const relayPassHeader = 'x-relay-pass';

/// [route] (`/peek`, `/usage`, `/chain`) on the relay whose hub is at [hubUrl] (`wss://satellite.im/hub` gives
/// `https://satellite.im<route>`), with [query]. Null where the hub isn't reached the way a page is (a relay hosted in an
/// app, or an address that isn't ws or wss).
Uri? relayHttpAt(String hubUrl, String route, {Map<String, String>? query}) {
  final hub = Uri.tryParse(hubUrl.trim());
  if (hub == null || !(hub.scheme == 'wss' || hub.scheme == 'ws') || hub.host.isEmpty) return null;
  final at = hub.path.endsWith('/hub') ? hub.path.substring(0, hub.path.length - 4) : '';
  return Uri(scheme: hub.scheme == 'wss' ? 'https' : 'http', host: hub.host, port: hub.hasPort ? hub.port : null, path: '$at$route', queryParameters: query);
}
