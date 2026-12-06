/// Uplink's name on the web (Matt, 2026-12-04: "we should migrate everything through our satellite.im domain and
/// depricate all gogho.st ones"): the site, its docs and downloads, the relay, and every link the app makes.
///
/// gogho.st (Uplink's name from 2026-11-15) and ghost-sms.com (before that) still answer, on the same box, what
/// installed copies and links from before ask of them (tool/deploy-site.mjs): a build from before dials gogho.st's
/// relay and updates from it, and the links it made are opened there. So the app still reads its links under gogho.st,
/// and takes any of the names for Uplink's own relay.
library;

/// The site's host.
const siteHost = 'satellite.im';

/// The site's address, with no slash after it.
const siteUrl = 'https://$siteHost';

/// Where the apps reach the backend (Matt, 2026-12-05: "deepspaceshipping.co which will be the domain name for all
/// backend actions and updates"): the relay's hub and pairing channels, its plain HTTP, the Discord bot and the update
/// feeds. The same box as [siteHost] (tool/deploy-site.mjs), which still answers all of it for copies from before; the
/// other official relays are `<code>.deepspaceshipping.co` (lib/net/official_relays.dart). Links people open stay
/// under [siteHost].
const backendHost = 'deepspaceshipping.co';

/// The backend's address, with no slash after it.
const backendUrl = 'https://$backendHost';

/// The names the site had before, newest first.
const formerSiteHosts = ['gogho.st', 'ghost-sms.com'];

/// Whether [host] is one of Uplink's own names for this box, now or before ([backendHost] too), with `www.` or without,
/// in any case.
bool isSiteHost(String host) {
  var h = host.trim().toLowerCase();
  if (h.startsWith('www.')) h = h.substring(4);
  return h == siteHost || h == backendHost || h == 'sea.$backendHost' || formerSiteHosts.contains(h);
}

/// The hosts a link the app reads may be under, as part of a pattern: satellite.im, and gogho.st for links made
/// before the move. Links under ghost-sms.com were never read by the app, and still aren't.
const linkHostPattern = r'(?:satellite\.im|gogho\.st)';
