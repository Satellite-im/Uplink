/// The Wallet plugin's own page: connecting a wallet, what is connected, and letting go of it (Matt, 2026-11-28: "a
/// plugin to enable a crypto wallet in app through wallet connect or metamask or something"). What a connection is and
/// where it is kept is lib/wallet/wallet.dart; here it is drawn.
///
/// Connecting shows the pairing's address three ways: as a QR code (a wallet on another device scans it: how a
/// computer is connected), as a link to copy (any wallet takes one pasted into its WalletConnect field), and, on a
/// phone, by the name of a wallet that opens such a link itself. The page waits; the wallet's approval turns it into
/// the connected page by itself.
library;

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../analytics/analytics.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../desktop/ui/qr.dart';
import '../../kit/semantic_colors.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../wallet/chains.dart';
import '../../wallet/wallet.dart';
import '../common.dart';
import 'coin_icon.dart';
import '../dialup/bevel.dart' show isBevelChrome;

/// Copies [text] and says [said].
void walletCopy(BuildContext context, String text, String said) {
  unawaited(Clipboard.setData(ClipboardData(text: text)));
  toast(context, said);
}

/// Keeps the wallet's line up while a page that uses it is open, and hears what the wallet said as the app comes back
/// to the front (the person was away in their wallet, approving).
mixin WalletAttending<T extends StatefulWidget> on State<T> implements WidgetsBindingObserver {
  Wallet get wallet;

  void walletChanged() {
    if (mounted) setState(() {});
  }

  void attendWallet() {
    wallet.hold();
    wallet.addListener(walletChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(wallet.wake());
  }

  void leaveWallet() {
    WidgetsBinding.instance.removeObserver(this);
    wallet.removeListener(walletChanged);
    wallet.release();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(wallet.wake());
  }
}

class WalletScreen extends StatefulWidget implements UsagePage {
  const WalletScreen({super.key, this.wallet});

  /// For a test; the app's own otherwise.
  final Wallet? wallet;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'wallet';

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> with WidgetsBindingObserver, WalletAttending<WalletScreen> {
  @override
  Wallet get wallet => widget.wallet ?? Wallet.instance;

  @override
  void initState() {
    super.initState();
    attendWallet();
  }

  @override
  void dispose() {
    leaveWallet();
    // A pairing nobody is looking at is given up: its address is no longer on any screen. After this page has stopped
    // listening, since giving it up is told to whoever listens.
    wallet.cancelConnecting();
    super.dispose();
  }

  void _disconnect() {
    final name = wallet.session?.peer.name ?? 'the wallet';
    showChoices(context, title: 'Disconnect $name? You can connect it again whenever you like.', choices: [
      Choice('Disconnect', Lucide.unlink, () => unawaited(wallet.disconnect()), danger: true),
    ]);
  }

  Future<void> _openIn(WalletApp app, String uri) async {
    final opened = await wallet.openIn(app, uri);
    if (!opened && mounted) toast(context, 'Couldn\'t open ${app.name}. Copy the link and paste it in your wallet instead.');
  }

  List<Widget> _connected(Tokens t) {
    final s = wallet.session!;
    final host = Uri.tryParse(s.peer.url)?.host ?? '';
    return [
      PaneSection(title: 'Connected wallet', footer: const Tr('Uplink never holds your keys or your coins. Every transfer is shown and approved in your wallet.'), children: [
        SettingRow(key: const ValueKey('wallet-connected'), icon: AppIcon(Lucide.circleCheck, size: 18), label: s.peer.name, hint: host.isEmpty ? null : Text(host)),
        for (final chain in WalletChain.all)
          if (wallet.addressOn(chain) case final address?)
            SettingRow(
              key: ValueKey('wallet-address-${chain.id}'),
              icon: NetworkIcon(chain, size: 22),
              label: chain.name,
              hint: Text(address, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), mono: true)),
              value: const Tr('Copy'),
              onPress: () => walletCopy(context, address, 'Address copied'),
            )
          else
            SettingRow(key: ValueKey('wallet-address-${chain.id}'), icon: AppIcon(Lucide.circleDashed, size: 18), label: chain.name, hint: Text('${s.peer.name} shared no account on ${chain.name}. Connect it again with ${chain.name} switched on to send there.')),
      ]),
      SizedBox(height: t.space(5)),
      ..._receiving(t),
      PaneSection(children: [
        SettingRow(key: const ValueKey('wallet-disconnect'), icon: AppIcon(Lucide.unlink, size: 18), label: 'Disconnect', labelColor: t.danger, hint: const Tr('Ends the connection here and in your wallet.'), onPress: _disconnect),
      ]),
    ];
  }

  /// How to receive each thing, network by network (Matt, 2026-11-28: "clear distinctions about how to deposit each so
  /// we dont get confused"). One address receives everything on both networks, and that is what confuses: USDC sent on
  /// Ethereum is USDC on Ethereum, and does not turn up as USDC on Monad. So each network says what it receives and
  /// what an exchange calls it, and the card under them says plainly that the two USDCs are apart.
  List<Widget> _receiving(Tokens t) {
    final chains = wallet.chains;
    if (chains.isEmpty) return const [];
    return [
      PaneSection(
        title: 'How to receive',
        footer: Text(
          '${_sameWords(chains)}, but each network keeps its own coins. USDC sent on Ethereum stays USDC on Ethereum and never shows up as USDC on Monad, Base or Solana, or the other way round. Tell whoever sends to you which network you want, and to choose it when they send. Moving USDC from one network to another takes a bridge.',
          key: const ValueKey('wallet-receive-note'),
        ),
        children: [
          for (final c in chains)
            SettingRow(
              key: ValueKey('wallet-receive-${c.id}'),
              icon: NetworkIcon(c, size: 22),
              label: 'On ${c.name}: ${[for (final a in WalletAsset.on(c)) a.symbol].join(' and ')}',
              hint: Text(c == WalletChain.ethereum
                  ? 'ETH, and USDC on Ethereum (an ERC-20 token). From an exchange, withdraw to your address on the network called Ethereum or ERC-20. Not Base, Arbitrum or any other.'.t
                  : c == WalletChain.base
                      ? 'ETH on Base, and USDC on Base. From an exchange, withdraw to your address on the network called Base. Not Ethereum or ERC-20: that is another network.'.t
                      : c == WalletChain.solana
                          ? 'SOL, and USDC on Solana (an SPL token). From an exchange, withdraw to your Solana address on the network called Solana or SPL. Not Ethereum, Base or any other.'.t
                          : 'MON, and USDC on Monad. From an exchange, withdraw to your address on the network called Monad. If it isn\'t offered there, the exchange can\'t send to Monad.'.t),
              value: const Tr('Copy'),
              onPress: () => walletCopy(context, wallet.addressOn(c)!, 'Address copied'),
            ),
        ],
      ),
      SizedBox(height: t.space(5)),
    ];
  }

  /// Which networks share an address: Ethereum's kind all do, Solana has its own.
  static String _sameWords(List<WalletChain> chains) {
    final evm = [for (final c in chains) if (!c.isSolana) c];
    final own = evm.length == chains.length ? '' : (evm.isEmpty ? 'Solana has an address of its own' : 'Solana has an address of its own, and the others share one');
    if (own.isNotEmpty) return own;
    return 'It\'s the same address on ${evm.length > 2 ? 'every network' : (evm.length > 1 ? 'both networks' : evm.single.name)}';
  }

  List<Widget> _connecting(Tokens t, String uri) => [
        PaneSection(
          title: wallet.onPhone ? 'Open it in your wallet' : 'Scan it with your wallet',
          description: Text(wallet.onPhone ? 'Choose your wallet, or copy the link and paste it into your wallet\'s WalletConnect field. Then approve the connection there.'.t : 'In your wallet\'s app, choose WalletConnect or its scanner and point it at this code. Then approve the connection there.'.t),
          footer: const Tr('Waiting for your wallet. This code is good for five minutes.'),
          children: [
            SettingRowBox(
              child: Center(child: Padding(padding: EdgeInsets.symmetric(vertical: t.space(2)), child: QrView(key: const ValueKey('wallet-qr'), data: uri, size: 232, radius: isBevelChrome(t) ? 0 : 14, label: 'The wallet connection, as a QR code'))),
            ),
            if (wallet.onPhone)
              for (final app in WalletApp.known)
                SettingRow(key: ValueKey('wallet-open-${app.name}'), icon: AppIcon(Lucide.externalLink, size: 18), label: 'Open ${app.name}', onPress: () => unawaited(_openIn(app, uri))),
            SettingRow(key: const ValueKey('wallet-copy-link'), icon: AppIcon(Lucide.copy, size: 18), label: 'Copy the link', hint: const Tr('For a wallet\'s WalletConnect field. Anyone with it could answer in your place, so paste it only into your wallet.'), onPress: () => walletCopy(context, uri, 'Link copied')),
          ],
        ),
        SizedBox(height: t.space(5)),
        PaneSection(children: [
          SettingRow(key: const ValueKey('wallet-cancel'), icon: AppIcon(Lucide.x, size: 18), label: 'Cancel', onPress: wallet.cancelConnecting),
        ]),
      ];

  List<Widget> _idle(Tokens t) => [
        PaneSection(
          title: 'Your wallet',
          description: const Tr('Connect a wallet you already have, like MetaMask, Phantom or Rainbow, to send ETH, MON, SOL and USDC to friends from a chat.'),
          footer: Text(wallet.connectProblem ?? 'Uplink never holds your keys or your coins. Every transfer is shown and approved in your wallet.'.t, key: const ValueKey('wallet-problem')),
          children: [
            if (wallet.setUp) ...[
              SettingRow(key: const ValueKey('wallet-connect'), icon: AppIcon(LucideMore.wallet, size: 18), label: 'Connect a wallet', hint: const Tr('Over WalletConnect. Your wallet asks you before it shares anything.'), onPress: () => unawaited(wallet.startConnecting())),
              _worksWith(t),
            ] else
              SettingRow(key: const ValueKey('wallet-not-set-up'), icon: AppIcon(Lucide.circleAlert, size: 18), label: 'Not available here', hint: const Tr('This build of Uplink wasn\'t given what it needs to connect a wallet. On a phone or a computer, update Uplink; a page in a browser can\'t connect one yet.')),
          ],
        ),
      ];

  /// The wallets known to connect, by name (GMFB-129; WalletApp.worksWith), and that an exchange account doesn't.
  Widget _worksWith(Tokens t) => SettingRowBox(
        key: const ValueKey('wallet-works-with'),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.space(2)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: t.space(1) + 2, runSpacing: t.space(1) + 2, children: [
              for (final name in WalletApp.worksWith)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: 3),
                  decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.lenOf('1rem'))),
                  child: Text(name, style: pageText(t, t.fontSize('xs'), weight: 'medium', color: t.color('app-ink-2'))),
                ),
            ]),
            SizedBox(height: t.space(2)),
            Text('Works with these and any other wallet that has WalletConnect. An exchange account, like Binance or Kraken, can\'t connect: send from it to your wallet instead.'.t, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final uri = wallet.connectUri;
    return GhostPage(
      title: 'Wallet',
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: LayoutBuilder(builder: (context, box) {
          final side = box.maxWidth > 640 + 2 * t.space(4) ? (box.maxWidth - 640) / 2 : t.space(4);
          return ListView(padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(8) + MediaQuery.paddingOf(context).bottom), children: [
            if (!wallet.loaded) const SizedBox.shrink() else if (wallet.session != null) ..._connected(t) else if (uri != null) ..._connecting(t, uri) else ..._idle(t),
          ]);
        }),
      ),
    );
  }
}

/// The Wallet plugin's row on its own settings card: what is connected, and the way to its page.
class WalletSettingsRow extends StatefulWidget implements PaneRow {
  const WalletSettingsRow({super.key, this.wallet});
  final Wallet? wallet;

  @override
  State<WalletSettingsRow> createState() => _WalletSettingsRowState();
}

class _WalletSettingsRowState extends State<WalletSettingsRow> {
  Wallet get _wallet => widget.wallet ?? Wallet.instance;

  @override
  void initState() {
    super.initState();
    _wallet.addListener(_changed);
    unawaited(_wallet.load());
  }

  @override
  void dispose() {
    _wallet.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = _wallet.session;
    final first = _wallet.chains.isEmpty ? null : _wallet.addressOn(_wallet.chains.first);
    return SettingRow(
      key: const ValueKey('wallet-row'),
      icon: AppIcon(LucideMore.wallet, size: 18),
      label: 'Your wallet',
      hint: Text(s == null ? (_wallet.setUp ? 'None connected yet.'.t : 'Not available in this build of Uplink.'.t) : '${s.peer.name}${first == null ? '' : ' · ${shortAddress(first)}'}'),
      value: Text(s == null ? 'Connect'.t : 'Connected'.t),
      onPress: () => push<void>(context, (_) => WalletScreen(wallet: widget.wallet)),
    );
  }
}
