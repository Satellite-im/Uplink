/// The Wallet plugin's own page: connecting a wallet, what is connected, and letting go of it (Matt, 2026-11-28: "a
/// plugin to enable a crypto wallet in app through wallet connect or metamask or something"). What a connection is and
/// where it is kept is lib/wallet/wallet.dart; here it is drawn.
///
/// Connecting shows the pairing's address three ways: as a QR code (a wallet on another device scans it: how a
/// computer is connected), as a link to copy (any wallet takes one pasted into its WalletConnect field), and, on a
/// phone, by the name of a wallet that opens such a link itself. The page waits; the wallet's approval turns it into
/// the connected page by itself.
///
/// With an account on this device, the page is first the built-in wallet's (lib/wallet/own_wallet.dart; Matt,
/// 2026-12-08: "we need a way to generate a wallet from our account so we don't have to use an external account"): its
/// address on its chain (OwnChain: Monad's testnet for now), as text and as a QR code, what it holds of MON and Stardust, how to put MON in it, and connecting
/// another wallet instead.
///
/// Stardust is shown with a way to the chain's explorer (Matt, 2026-12-10: "Show stardust in wallet setting page with
/// link to block explorer"): the Uplink wallet's Stardust row opens its Stardust there, and with another wallet
/// connected the page still shows the Stardust of the wallet linked to the account, with the explorer's rows
/// (lib/ui/wallet/stardust_links.dart). Off an iPhone, as the explorer's rows always were.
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
import '../../platform_info.dart';
import '../../me/me.dart' show Me;
import '../../sms.dart' show Sms;
import '../../stardust/stardust_here.dart';
import '../../stardust/stardust_v2.dart' show StardustV2;
import '../../wallet/chains.dart';
import '../../wallet/wallet.dart';
import '../common.dart';
import 'coin_icon.dart';
import 'stardust_links.dart';
import 'stardust_move.dart';
import '../circles/circle_paid.dart' show PostBalancesSection;
import '../dialup/bevel.dart' show isBevelChrome;
import '../souls.dart' show stardustGold;

/// Copies [text] and says [said].
void walletCopy(BuildContext context, String text, String said) {
  unawaited(Clipboard.setData(ClipboardData(text: text)));
  toast(context, said);
}

/// What [c] receives and what an exchange calls it: the wallet's page and the wallet page's Deposit say it alike.
String walletReceiveWords(WalletChain c) => c == WalletChain.ethereum
    ? 'ETH, and USDC on Ethereum (an ERC-20 token). From an exchange, withdraw to your address on the network called Ethereum or ERC-20. Not Base, Arbitrum or any other.'.t
    : c == WalletChain.base
        ? 'ETH on Base, and USDC on Base. From an exchange, withdraw to your address on the network called Base. Not Ethereum or ERC-20: that is another network.'.t
        : c == WalletChain.solana
            ? 'SOL, and USDC on Solana (an SPL token). From an exchange, withdraw to your Solana address on the network called Solana or SPL. Not Ethereum, Base or any other.'.t
            : 'MON, and USDC on Monad. From an exchange, withdraw to your address on the network called Monad. If it isn\'t offered there, the exchange can\'t send to Monad.'.t;

/// How MON gets into the Uplink wallet: the testnet's faucet where it is on Monad's testnet ([test]), else an exchange.
String ownFundWords({required bool test}) => test
    ? 'Monad\'s testnet faucet (faucet.monad.xyz) gives test MON for nothing: paste your address there. Coins on Monad\'s main network or any other don\'t arrive here.'.t
    : 'From an exchange or another wallet, on the network called Monad. Not Ethereum or any other: coins sent there don\'t arrive here. A little MON is enough for many transfers.'.t;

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
  const WalletScreen({super.key, this.wallet, this.pane = false, this.open});

  /// Drawn inside Settings › Wallet's pane (Matt, 2026-12-08: "also add a wallet settings page to connect wallets"):
  /// the same rows, with no page of its own around them.
  final bool pane;

  /// For a test; the app's own otherwise.
  final Wallet? wallet;

  /// Opens a page of the chain's explorer; the browser unless a test says.
  final OpenUrl? open;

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
    // The relay's word on Stardust on chain comes with the souls message: the balance shown follows it.
    Me.instance.addListener(walletChanged);
  }

  @override
  void dispose() {
    Me.instance.removeListener(walletChanged);
    leaveWallet();
    // A pairing nobody is looking at is given up: its address is no longer on any screen. After this page has stopped
    // listening, since giving it up is told to whoever listens.
    wallet.cancelConnecting();
    super.dispose();
  }

  /// What the built-in wallet holds, by asset id, once read; and which address that was read for.
  final Map<String, BigInt?> _holds = {};
  String? _readFor;

  void _readOwn(String address) {
    if (_readFor == address) return;
    _readFor = address;
    _holds.clear();
    for (final a in WalletAsset.builtIn) {
      unawaited(wallet.balance(a.chain, asset: a.native ? null : a).then((b) {
        if (mounted && _readFor == address) setState(() => _holds[a.id] = b);
      }));
    }
  }

  void _readAgain() {
    final a = _readFor;
    if (a == null) return;
    setState(() => _readFor = null);
    _readOwn(a);
  }

  Widget _held(Tokens t, WalletAsset a) {
    final h = _holds[a.id];
    final style = pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink-2'));
    if (!_holds.containsKey(a.id)) return Text('…', style: style);
    if (h == null) return Text('Couldn\'t read'.t, style: style);
    return Text('${coinsAbout(h, places: a.places, most: 4)} ${a.symbol}', key: ValueKey('wallet-own-held-${a.id}'), style: style);
  }

  void _go(String url) => unawaited((widget.open ?? Sms.instance.openLink)(url));

  /// [value] with the mark of a page that opens in the browser after it.
  Widget _toExplorer(Tokens t, Widget value) => Row(mainAxisSize: MainAxisSize.min, children: [value, SizedBox(width: t.space(2)), AppIcon(Lucide.externalLink, size: 16, color: t.color('app-ink-3'))]);

  /// The built-in wallet's page: its address, what it holds, how to fund it, and another wallet instead.
  List<Widget> _own(Tokens t) {
    final own = wallet.own!;
    final address = own.address;
    _readOwn(address);
    final mono = pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), mono: true);
    final other = wallet.session;
    final stardust = WalletAsset.stardust;
    final v2 = Me.instance.chain;
    final chain = OwnChain.chain, mon = WalletAsset.nativeOf(chain);
    final test = chain == WalletChain.monadTestnet;
    // This wallet's Stardust on the explorer, where Stardust is on the chain: off an iPhone (StardustHere), as the
    // explorer's rows always were.
    final explorer = (stardust != null || v2 != null) && StardustHere.spends ? StardustV2.instance.onChain.holdingsPage(address) : null;
    // Stardust v2's, as the relay says this wallet holds it; the explorer only where this is the wallet linked.
    final v2Here = v2?.linkedTo(address) ?? false, v2Page = v2Here ? explorer : null;
    // Another wallet linked to the account (a WalletConnect one): the account's Stardust is that wallet's, shown on its
    // page and the Stardust page, and none of it on this one (Matt, 2026-12-10: "once that wallet is linked the built
    // in wallet shouldn't show balances").
    final linkedElsewhere = v2?.wallet != null && !v2Here;
    final v2Held = Text(v2Here ? '${v2!.balance} SDUST' : '—', key: const ValueKey('wallet-own-held-stardust-v2'), style: pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink-2')));
    return [
      PaneSection(
        title: 'Your Uplink wallet',
        description: Text('Made from your account, so there is nothing to install: the same wallet on every device signed in to it. It is on {network} alone, for MON, which pays each transfer\'s fee, and Stardust.'.tf({'network': chain.name})),
        footer: const Tr('Its key is made from your account\'s recovery words and never leaves this device. Anyone with your recovery words has this wallet too, so keep them safe. Nothing is sent until you approve it here.', key: ValueKey('wallet-own-keys')),
        children: [
          SettingRow(
            key: const ValueKey('wallet-own-address'),
            icon: NetworkIcon(OwnChain.chain, size: 22),
            label: 'Your address on {network}'.tf({'network': OwnChain.chain.name}),
            // An address reads left to right in every language.
            hint: Directionality(textDirection: TextDirection.ltr, child: Text(address, style: mono)),
            value: const Tr('Copy'),
            onPress: () => walletCopy(context, address, 'Address copied'.t),
          ),
          SettingRowBox(
            child: Center(child: Padding(padding: EdgeInsets.symmetric(vertical: t.space(2)), child: QrView(key: const ValueKey('wallet-own-qr'), data: address, size: 184, radius: isBevelChrome(t) ? 0 : 14, label: 'Your wallet address, as a QR code'))),
          ),
          SettingRow(key: const ValueKey('wallet-own-mon'), icon: CoinIcon(mon, size: 22), label: 'MON', hint: Text(test ? 'Monad\'s test coin, worth nothing. Pays each transfer\'s fee.'.t : 'Monad\'s own coin. Pays each transfer\'s fee.'.t), value: _held(t, mon), onPress: _readAgain),
          // Stardust v2, where the chain is the only ledger: the token the relay names, as it says this wallet holds it.
          // There is nothing to withdraw or deposit: it is in the wallet already.
          if (linkedElsewhere)
            const SizedBox.shrink()
          else if (v2 != null)
            SettingRow(
              key: const ValueKey('wallet-own-stardust'),
              icon: AppIcon(Lucide.sparkles, size: 18, color: stardustGold(t)),
              label: 'Stardust',
              hint: v2Here ? null : const Tr('Another wallet is linked to your account, so Stardust can\'t be spent from here.'),
              value: v2Page == null ? v2Held : _toExplorer(t, v2Held),
              onPress: v2Page == null ? null : () => _go(v2Page),
            )
          else if (stardust != null) ...[
            SettingRow(
              key: const ValueKey('wallet-own-stardust'),
              icon: AppIcon(Lucide.sparkles, size: 18, color: stardustGold(t)),
              label: 'Stardust',
              value: explorer == null ? _held(t, stardust) : _toExplorer(t, _held(t, stardust)),
              onPress: explorer == null ? _readAgain : () => _go(explorer),
            ),
            // Not on an iPhone at first: Stardust moved in and out as a token is kept off it for the App Store's rules on
            // in-app currency (docs/stardust_token.md).
            if (!PlatformInfo.isIOS) ...[
              SettingRow(
                key: const ValueKey('wallet-own-withdraw'),
                icon: AppIcon(Lucide.arrowDownToLine, size: 18),
                label: 'Withdraw Stardust from Uplink',
                hint: const Tr('Your Stardust in the app, as tokens in this wallet.'),
                onPress: () => unawaited(push(context, (_) => StardustMoveScreen(deposit: false, wallet: wallet)).then((_) => _readAgain())),
              ),
              SettingRow(
                key: const ValueKey('wallet-own-deposit'),
                icon: AppIcon(Lucide.arrowUpToLine, size: 18),
                label: 'Deposit Stardust into Uplink',
                hint: const Tr('Tokens in this wallet, back as Stardust to spend in the app.'),
                onPress: () => unawaited(push(context, (_) => StardustMoveScreen(deposit: true, wallet: wallet)).then((_) => _readAgain())),
              ),
            ],
          ] else
            SettingRow(key: const ValueKey('wallet-own-stardust'), icon: AppIcon(Lucide.sparkles, size: 18, color: stardustGold(t)), label: 'Stardust', hint: Text('Not on {network} yet. Your Stardust is kept by Uplink until it is.'.tf({'network': chain.name})), value: Text('—', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')))),
        ],
      ),
      // Stardust put aside for posts in paid circles, and taking it back (lib/ui/circles/circle_paid.dart).
      const PostBalancesSection(),
      // The token, the bridge and this wallet's Stardust on the explorer: off an iPhone, as moving Stardust is.
      if (explorer != null && !linkedElsewhere) ...[SizedBox(height: t.space(5)), StardustChainLinks(chain: StardustV2.instance.onChain, address: address, open: widget.open)],
      SizedBox(height: t.space(5)),
      PaneSection(
        title: 'Add MON',
        children: [
          SettingRow(
            key: const ValueKey('wallet-own-fund'),
            icon: AppIcon(Lucide.arrowDownToLine, size: 18),
            label: 'Send MON to your address',
            hint: Text(ownFundWords(test: test)),
            value: const Tr('Copy'),
            onPress: () => walletCopy(context, address, 'Address copied'.t),
          ),
        ],
      ),
      SizedBox(height: t.space(5)),
      PaneSection(
        title: 'Another wallet',
        footer: wallet.connectProblem == null ? null : Text(wallet.connectProblem!, key: const ValueKey('wallet-problem')),
        children: [
          if (other != null)
            SettingRow(key: const ValueKey('wallet-use-other'), icon: AppIcon(LucideMore.wallet, size: 18), label: 'Use {wallet} instead'.tf({'wallet': other.peer.name}), hint: const Tr('It stays connected. You can come back to your Uplink wallet whenever you like.'), onPress: () => unawaited(wallet.useOwn(false)))
          else if (wallet.setUp)
            SettingRow(key: const ValueKey('wallet-connect'), icon: AppIcon(LucideMore.wallet, size: 18), label: 'Connect another wallet', hint: const Tr('MetaMask, Phantom, Rainbow and others, over WalletConnect. While it is connected, it is used in place of your Uplink wallet.'), onPress: () => unawaited(wallet.startConnecting()))
          else
            SettingRow(key: const ValueKey('wallet-not-set-up'), icon: AppIcon(Lucide.circleAlert, size: 18), label: 'Not available here', hint: const Tr('This build of Uplink can\'t connect another wallet. Your Uplink wallet works without one.')),
        ],
      ),
    ];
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
      ..._stardust(t),
      PaneSection(children: [
        if (wallet.own != null)
          SettingRow(key: const ValueKey('wallet-use-own'), icon: AppIcon(LucideMore.wallet, size: 18), label: 'Use your Uplink wallet instead', hint: Text('The one made from your account, on {network}. This wallet stays connected.'.tf({'network': OwnChain.chain.name})), onPress: () => unawaited(wallet.useOwn(true))),
        SettingRow(key: const ValueKey('wallet-disconnect'), icon: AppIcon(Lucide.unlink, size: 18), label: 'Disconnect', labelColor: t.danger, hint: const Tr('Ends the connection here and in your wallet.'), onPress: _disconnect),
      ]),
    ];
  }

  /// With another wallet connected, the account's Stardust: what the wallet linked to it holds, and the explorer's rows
  /// for it, the token and the bridge. The linked wallet is the one Stardust is in, whichever is connected here; with
  /// none linked yet, the connected wallet's own Stardust on the explorer. Off an iPhone, as on the Uplink wallet's page.
  List<Widget> _stardust(Tokens t) {
    final v2 = Me.instance.chain;
    if (!StardustHere.spends || (v2 == null && WalletAsset.stardust == null)) return const [];
    final linked = v2?.wallet;
    final address = linked == null ? _evmAddress : (EthAddress.tidy(linked) ?? linked);
    return [
      StardustChainLinks(chain: StardustV2.instance.onChain, address: address, held: linked == null ? null : '${v2!.balance} SDUST', open: widget.open),
      SizedBox(height: t.space(5)),
    ];
  }

  /// The connected wallet's address on a network of Ethereum's kind, where Stardust's chain is one; null with none.
  String? get _evmAddress {
    for (final c in wallet.chains) {
      if (!c.isSolana) return wallet.addressOn(c);
    }
    return null;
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
              hint: Text(walletReceiveWords(c)),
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
    List<Widget> rows() => [
      if (!wallet.loaded)
        const SizedBox.shrink()
      else if (wallet.session != null && !wallet.usingOwn)
        ..._connected(t)
      else if (uri != null)
        ..._connecting(t, uri)
      else if (wallet.usingOwn)
        ..._own(t)
      else
        ..._idle(t),
    ];
    if (widget.pane) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows());
    return GhostPage(
      title: 'Wallet',
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: LayoutBuilder(builder: (context, box) {
          final side = box.maxWidth > 640 + 2 * t.space(4) ? (box.maxWidth - 640) / 2 : t.space(4);
          return ListView(padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(8) + MediaQuery.paddingOf(context).bottom), children: rows());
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
    final own = _wallet.usingOwn;
    final first = _wallet.chains.isEmpty ? null : _wallet.addressOn(_wallet.chains.first);
    return SettingRow(
      key: const ValueKey('wallet-row'),
      icon: AppIcon(LucideMore.wallet, size: 18),
      label: 'Your wallet',
      hint: Text(own
          ? '${'Your Uplink wallet'.t}${first == null ? '' : ' · ${shortAddress(first)}'}'
          : s == null
              ? (_wallet.setUp ? 'None connected yet.'.t : 'Not available in this build of Uplink.'.t)
              : '${s.peer.name}${first == null ? '' : ' · ${shortAddress(first)}'}'),
      value: Text(own ? 'Built in'.t : (s == null ? 'Connect'.t : 'Connected'.t)),
      onPress: () => push<void>(context, (_) => WalletScreen(wallet: widget.wallet)),
    );
  }
}

/// Settings › Wallet's line under its name: the wallet in use.
String walletSummary({Wallet? wallet}) {
  final w = wallet ?? Wallet.instance;
  if (!w.loaded) unawaited(w.load());
  if (w.usingOwn) return 'Your Uplink wallet'.t;
  final s = w.session;
  return s == null ? 'None connected yet.'.t : s.peer.name;
}
