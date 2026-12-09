/// Wallet: coins sent to a friend from a chat with them, from a wallet of the person's own (Matt, 2026-11-28: "Is it
/// possible to make a plugin to enable a crypto wallet in app through wallet connect or metamask or something with the
/// ability to send crypto between friends within the app?"; then "Support Monad and Ethereum sends, go ahead with this
/// and call the plugin whatever wallet provider we use or just Wallet"). The connection is lib/wallet/wallet.dart's,
/// over WalletConnect; the pages and the cards are lib/ui/wallet/; docs/wallet.md says how it all fits.
///
/// A plugin of the app's own and not a pack from the Marketplace: a pack is data, with no network and no screens
/// (docs/marketplace.md), and this needs both. Off until added, since it reaches two outside services once used:
/// WalletConnect's relay, and the chains' public servers.
///
/// What it adds is in a chat with one friend by username: Send coins and Share my wallet address in the composer's +,
/// and the three cards (an ask, an address, a payment) drawn as cards. The cards are drawn whether or not this is
/// added, as what the friend says; added, a payment is looked up on its chain before a card says coins were sent.
library;

import '../art/app_icon.dart' show LucideIcon;
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../ui/wallet/wallet_screen.dart';
import 'plugin.dart';

class WalletPlugin extends GhostPlugin {
  const WalletPlugin();

  static const pluginId = 'wallet';

  @override
  String get id => pluginId;

  @override
  String get name => 'Wallet';

  @override
  String get description => 'Send coins to a friend from a chat: MON and Stardust from your Uplink wallet, made from your account\'s recovery words and kept on this device; or ETH, MON, SOL and USDC from a wallet you connect over WalletConnect, which never gives Uplink its keys.';

  @override
  LucideIcon get icon => LucideMore.circleDollarSign;

  // It reaches outside services once used, so it is chosen: off.
  @override
  bool get onByDefault => false;

  @override
  String get hue => 'amber';

  @override
  PluginShelf get shelf => PluginShelf.tools;

  @override
  String get tagline => 'Send coins to a friend, from your own wallet.';

  @override
  String get pitch => 'Send MON and Stardust from your Uplink wallet, or ETH, MON, SOL and USDC from MetaMask or another wallet you connect, to a friend from your chat. You approve every transfer.';

  @override
  List<String> get adds => const [
        'Send coins in the + of a chat with a friend',
        'ETH and USDC on Ethereum, MON and USDC on Monad, ETH and USDC on Base, SOL and USDC on Solana, each named with its network',
        'How to receive each, network by network, on your wallet\'s page',
        'A card in the chat, checked against the chain before it says coins were sent',
        'Share my wallet address, which is how a friend learns where to send',
        'Any wallet that speaks WalletConnect: MetaMask, Phantom, Rainbow, Trust Wallet and others',
      ];

  @override
  List<PluginReach> get reaches => const [
        PluginReach(Lucide.keyRound, 'Your keys, kept on your devices', 'The Uplink wallet\'s key is made from your recovery words on your own devices and never leaves them. A wallet you connect keeps its own keys, and Uplink never has them. Either way, a transfer is sent only once you approve it.'),
        PluginReach(Lucide.globe, 'WalletConnect\'s relay, while a wallet is connected or asked', 'It carries sealed messages between Uplink and your wallet and can\'t read them. It sees this device\'s internet address.'),
        PluginReach(LucideMore.landmark, 'Public servers of Ethereum, Monad, Base and Solana, to read the chains', 'Asked, through your relay, whether a transfer went through and what your address holds. They see the relay\'s address, never this device\'s, and what was asked.'),
        PluginReach(Lucide.users, 'A friend you share your address with', 'Sealed, as your messages to them are. Anyone who has an address can see what it holds and every transfer it has made.'),
      ];

  @override
  List<PluginSetting> get settings => const [
        PluginSetting.note(label: 'In a chat with a friend', hint: 'Press + beside the message box, then Send coins. A friend shares their address with you first: ask for it from the same page.', icon: LucideMore.messageCircle),
        PluginSetting.note(label: 'Coins sent can\'t be taken back', hint: 'A transfer is final once your wallet sends it. Uplink can\'t undo one, and neither can the friend\'s app.', icon: Lucide.triangleAlert),
      ];

  @override
  List<SlotFill> get slots => [
        Slots.settings.fill((context, place, prefs) => const [WalletSettingsRow()]),
      ];
}
