/// A walk through earning Stardust (Matt, 2026-12-08: "Add a popup for users to walk them through the referral program
/// and give them directions on how to earn stardust by referring friends and a second tab to setup a wallet to recieve
/// stardust").
///
/// Two tabs on one sheet: **Invite friends**, the referral steps with this person's own code where it has one
/// (relay/lib/referrals.dart), and **Your wallet**, the Uplink wallet made from the account linked for withdrawing
/// (lib/stardust/stardust_bridge_api.dart's link) with what can and can't be withdrawn. Shown once to everyone with a
/// username ([showStardustGuideIfDue], after What's new), and again from the Stardust sheet.
///
/// The wallet tab is left out where Stardust is never withdrawn: an iPhone (App Store 3.1.1 and 3.1.5(b), as the wallet
/// page's buttons are) and a browser, which has no built-in wallet.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../me/me.dart';
import '../platform_info.dart';
import '../sms.dart' show Sms;
import '../stardust/stardust_bridge_api.dart';
import '../stardust/stardust_chain.dart';
import '../stardust/stardust_v2.dart' show StardustV2;
import '../store_build.dart';
import '../wallet/wallet.dart';
import 'common.dart';
import 'network.dart' show dayWords;
import 'referral_page.dart';
import 'souls.dart' show stardustGold;
import 'wallet/stardust_links.dart' show OpenUrl;
import 'wallet/stardust_move.dart';
import 'wallet/wallet_screen.dart';

/// Kept with the device's choices once the guide has been shown.
const stardustGuideSeenKey = 'stardust_guide_seen';

/// Whether this device can show the wallet tab: one that withdraws Stardust.
bool get stardustGuideHasWallet => !PlatformInfo.isWeb && !PlatformInfo.isIOS && !StoreBuild.on;

/// Shows the guide once, to someone with a username: called after What's new. Never under a test, where the frame is
/// pumped by hand.
Future<void> showStardustGuideIfDue(BuildContext context) async {
  if (PlatformInfo.environment.containsKey('FLUTTER_TEST')) return;
  final app = AppState.of(context);
  if (app.flag(stardustGuideSeenKey, fallback: false) || Me.instance.username == null) return;
  app.setFlag(stardustGuideSeenKey, true);
  await showStardustGuide(context);
}

/// The guide, open on [wallet]'s tab or the invite one.
Future<void> showStardustGuide(BuildContext context, {bool wallet = false, Wallet? walletFor, StardustBridgeApi? api}) {
  final nav = Navigator.of(context, rootNavigator: true);
  return showChoices(
    context,
    header: StardustGuide(
      startOnWallet: wallet && stardustGuideHasWallet,
      wallet: walletFor,
      api: api,
      open: (page) {
        nav.pop();
        unawaited(push<void>(nav.context, (_) => page));
      },
    ),
    choices: [Choice('Done', Lucide.check, () {})],
  );
}

class StardustGuide extends StatefulWidget {
  const StardustGuide({super.key, this.startOnWallet = false, this.wallet, this.api, required this.open, this.withWallet, this.openUrl});
  final bool startOnWallet;

  /// For a test; the app's own otherwise.
  final Wallet? wallet;
  final StardustBridgeApi? api;

  /// Whether the wallet tab is there; [stardustGuideHasWallet] unless a test says.
  final bool? withWallet;

  /// Opens a page of the chain's explorer; the browser unless a test says.
  final OpenUrl? openUrl;

  /// Closes the guide and opens [page] (Invite friends, the wallet, withdrawing).
  final void Function(Widget page) open;

  @override
  State<StardustGuide> createState() => _StardustGuideState();
}

class _StardustGuideState extends State<StardustGuide> {
  late bool _onWallet = widget.startOnWallet;
  late final Wallet _wallet = widget.wallet ?? Wallet.instance;
  StardustBridgeApi? _apiMade;
  StardustBridgeApi get _api => widget.api ?? (_apiMade ??= StardustBridgeApi.live());

  Map<String, dynamic>? _referral;
  StardustStanding? _standing;
  bool _walletRead = false, _busy = false;
  String? _said;

  bool get _hasWallet => widget.withWallet ?? stardustGuideHasWallet;

  @override
  void initState() {
    super.initState();
    unawaited(Me.instance.referral().then((s) {
      if (mounted) setState(() => _referral = s);
    }, onError: (_) {}));
    if (_hasWallet) unawaited(_readWallet());
  }

  Future<void> _readWallet() async {
    try {
      await _wallet.load();
    } catch (_) {}
    StardustStanding? s;
    try {
      s = await _api.standing();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _standing = s;
        _walletRead = true;
      });
    }
  }

  String? get _address => _wallet.own?.address;
  bool get _linked => _v2 ? Me.instance.chain!.linkedTo(_address) : _standing?.wallet != null && _address != null && _standing!.wallet == _address!.toLowerCase();

  Future<void> _link() async {
    final own = _wallet.own;
    if (own == null || _busy) return;
    setState(() {
      _busy = true;
      _said = null;
    });
    try {
      final ready = await _api.link(own.address, own.signText);
      _said = DateTime.fromMillisecondsSinceEpoch(ready).isAfter(DateTime.now()) ? 'Linked. Stardust can be withdrawn to it from {date}.'.tf({'date': dayWords(ready)}) : 'Linked.'.t;
    } on StardustMoveError catch (e) {
      _said = e.message;
    } catch (_) {
      _said = 'The relay server did not answer.'.t;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _readWallet();
  }

  Widget _step(Tokens t, int n, String title, String words, {Key? key}) => Padding(
    key: key,
    padding: EdgeInsets.only(bottom: t.space(3)),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: t.color('app-paper-3'), shape: BoxShape.circle),
        child: Text('$n', style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
      ),
      SizedBox(width: t.space(3)),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink'), height: 1.3)),
          const SizedBox(height: 2),
          Text(words, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4)),
        ]),
      ),
    ]),
  );

  Widget _button(Tokens t, String label, LucideIcon icon, VoidCallback? onPressed, {required Key key, bool strong = true}) => GlacierPressable(
    key: key,
    onPressed: onPressed,
    semanticLabel: label,
    builder: (context, state) => Container(
      padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(3)),
      decoration: BoxDecoration(
        color: strong ? t.color(state.pressed ? 'app-ink-2' : 'app-ink') : t.color(state.pressed ? 'app-paper-3' : 'app-paper'),
        borderRadius: BorderRadius.circular(t.radius('full')),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        AppIcon(icon, size: 18, color: strong ? t.color('app-paper') : t.color('app-ink')),
        SizedBox(width: t.space(2)),
        Flexible(child: Text(label, style: pageText(t, t.fontSize('md'), weight: 'bold', color: strong ? t.color('app-paper') : t.color('app-ink')))),
      ]),
    ),
  );

  List<Widget> _invite(Tokens t) {
    final s = _referral;
    final a = s?['amounts'] is Map ? s!['amounts'] as Map : const {};
    final join = '${a['join'] ?? 50}', active = '${a['active'] ?? 200}', phone = '${a['phone'] ?? 500}', days = '${a['days'] ?? 15}';
    final code = s?['code'] as String?;
    final needPhone = s?['needPhone'] == true;
    return [
      _step(
        t,
        1,
        'Get your code'.t,
        code != null
            ? 'Yours is {code}.'.tf({'code': code})
            : (needPhone ? 'Verify your phone number in Settings › Me first: one number, one code.'.t : 'It\'s on the Invite friends page once your phone number is verified.'.t),
        key: const ValueKey('guide-step-code'),
      ),
      _step(t, 2, 'Share it'.t, 'Send the invite to friends who aren\'t on Uplink yet. They enter your code in their first week.'.t),
      _step(t, 3, 'Earn as they settle in'.t, '{join} Stardust when they join, {active} more once they\'ve been active for {days} days, and {phone} more when they verify their phone number.'.tf({'join': join, 'active': active, 'days': days, 'phone': phone})),
      _step(t, 4, 'It unlocks with their number'.t, 'What a friend brings stays locked until they verify a phone number of their own. Stardust from friends spends in the app on name effects and VPN data.'.t),
      SizedBox(height: t.space(1)),
      _button(t, 'Open Invite friends'.t, Lucide.userPlus, () => widget.open(const ReferralPage()), key: const ValueKey('guide-open-invite')),
    ];
  }

  /// Whether the chain is the only ledger at the relay (Stardust v2), and the chain with its contracts.
  bool get _v2 => Me.instance.chain != null;
  StardustChain get _chain => StardustV2.instance.onChain;

  void _openUrl(String url) => unawaited((widget.openUrl ?? Sms.instance.openLink)(url));

  List<Widget> _walletTab(Tokens t) {
    final address = _address;
    final short = address == null ? '' : '${address.substring(0, 6)}…${address.substring(address.length - 4)}';
    final linkWords = !_walletRead
        ? 'Checking…'.t
        : address == null
        ? 'This device has no Uplink wallet. It is made from your account\'s recovery words, on the device that has them.'.t
        : _linked
        ? 'Your Uplink wallet {address} is linked.'.tf({'address': short})
        : 'Link your Uplink wallet {address} to your account. Stardust is only ever withdrawn to the wallet linked to it.'.tf({'address': short});
    return [
      _step(t, 1, 'You already have a wallet'.t, 'Uplink made one from your account, on Monad\'s test network. Nothing to install, no extra words to keep.'.t),
      _step(t, 2, 'Link it'.t, _said ?? linkWords, key: const ValueKey('guide-step-link')),
      // Stardust v2, where the chain is the only ledger: what is earned goes to the wallet by itself.
      if (_v2)
        _step(t, 3, 'It goes straight to your wallet'.t, 'Stardust you earn is sent to your linked wallet once it unlocks. Uplink pays the network\'s fee, and spending it costs no MON.'.t, key: const ValueKey('guide-step-v2'))
      else ...[
        _step(t, 3, 'Wait for it to unlock'.t, 'Your welcome gift and Stardust you earn can be withdrawn once your account and phone number are 30 days old. Stardust from friends stays in the app.'.t),
        _step(t, 4, 'Withdraw'.t, 'On the wallet page, choose Withdraw Stardust and approve the claim. It costs a little MON, the test coin, which the wallet page shows how to get.'.t),
      ],
      SizedBox(height: t.space(1)),
      if (address != null && _walletRead && !_linked) ...[
        _button(t, _busy ? 'Working…'.t : 'Link my Uplink wallet'.t, Lucide.link, _busy ? null : () => unawaited(_link()), key: const ValueKey('guide-link')),
        SizedBox(height: t.space(2)),
      ],
      _button(
        t,
        _linked && !_v2 ? 'Withdraw Stardust'.t : 'Open my wallet'.t,
        LucideMore.wallet,
        () => widget.open(_linked && !_v2 ? const StardustMoveScreen(deposit: false) : WalletScreen(wallet: _wallet)),
        key: const ValueKey('guide-open-wallet'),
        strong: address == null || _linked,
      ),
      // Stardust on the chain, for anyone to look at: the token's page, and this wallet's own Stardust transfers (v2's
      // token where the chain is the only ledger).
      if (_chain.tokenPage case final page?) ...[
        SizedBox(height: t.space(2)),
        _button(t, 'View Stardust on {explorer}'.tf({'explorer': _chain.explorerName}), Lucide.externalLink, () => _openUrl(page), key: const ValueKey('guide-view-token'), strong: false),
      ],
      if (address != null && _chain.holdingsPage(address) != null) ...[
        SizedBox(height: t.space(2)),
        _button(t, 'View my Stardust transactions'.t, Lucide.externalLink, () => _openUrl(_chain.holdingsPage(address)!), key: const ValueKey('guide-view-mine'), strong: false),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final wallet = _hasWallet && _onWallet;
    return Padding(
      key: const ValueKey('stardust-guide'),
      padding: EdgeInsets.fromLTRB(t.space(2), t.space(2), t.space(2), t.space(2)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          AppIcon(Lucide.sparkles, size: 22, color: stardustGold(t)),
          SizedBox(width: t.space(2)),
          Tr('Earn Stardust', style: pageText(t, t.fontSize('xl'), weight: 'bold', color: t.color('app-ink'))),
        ]),
        SizedBox(height: t.space(3)),
        if (_hasWallet) ...[
          GlacierSegmentedControl(
            key: const ValueKey('guide-tabs'),
            fullWidth: true,
            value: wallet ? 'wallet' : 'invite',
            ariaLabel: 'Earn Stardust'.t,
            onValueChange: (v) => setState(() => _onWallet = v == 'wallet'),
            options: const [
              GlacierSegmentedOption(value: 'invite', label: Tr('Invite friends')),
              GlacierSegmentedOption(value: 'wallet', label: Tr('Your wallet')),
            ],
          ),
          SizedBox(height: t.space(4)),
        ],
        ...(wallet ? _walletTab(t) : _invite(t)),
      ]),
    );
  }
}
