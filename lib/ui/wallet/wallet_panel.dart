/// The wallet's panel: a drawer that rises over the chat from the wallet in its message bar (Matt, 2026-11-28: "I'd like
/// to have a physical wallet icon in the chatbar that shows stats like balances send request etc", then "make the
/// wallet open in a drawer with better iconography and colors"). Everything the wallet does in a chat is a press away
/// from here:
///
/// - **Balances**: what the connected wallet holds of each asset, network by network, each named with its network
///   ("USDC on Monad"), read from the chains as the panel opens.
/// - **With this friend**: what has gone each way in this chat, by asset, counted from the payment cards the chain
///   confirmed, with how many are still on their way; and the friend's requests still to be paid.
/// - **Send**, **Request** and **Share my address**, and the wallet's own page.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../analytics/analytics.dart';
import '../../app_state.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../kit/semantic_colors.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../wallet/chains.dart';
import '../../wallet/pay_card.dart';
import '../../wallet/payments.dart';
import '../../wallet/wallet.dart';
import '../common.dart';
import '../drawer_head.dart';
import 'coin_icon.dart';
import 'wallet_cards.dart';
import 'wallet_request.dart';
import 'wallet_screen.dart';
import 'wallet_send.dart';

/// One payment card in a chat, and whether this account wrote it.
typedef ChatPayment = ({WalletPayment card, bool mine});

/// One request card in a chat, whether this account wrote it, and whether a payment of it is in the chat.
typedef ChatRequest = ({WalletRequest card, bool mine, bool paid});

/// What has gone each way in a chat, by asset: what the chain confirmed, and how many cards are still unconfirmed.
@visibleForTesting
({Map<WalletAsset, BigInt> sent, Map<WalletAsset, BigInt> received, int waiting}) chatTotals(List<ChatPayment> payments, PaymentState Function(WalletPayment card) stateOf) {
  final sent = <WalletAsset, BigInt>{}, received = <WalletAsset, BigInt>{};
  final seen = <String>{};
  var waiting = 0;
  for (final p in payments) {
    // One transfer, one count: a card repeated further up is the same coins.
    if (!seen.add(p.card.claim)) continue;
    final state = stateOf(p.card);
    if (state == PaymentState.confirmed) {
      final to = p.mine ? sent : received;
      to[p.card.asset] = (to[p.card.asset] ?? BigInt.zero) + p.card.value;
    } else if (state == PaymentState.pending || state == PaymentState.unknown) {
      waiting++;
    }
  }
  return (sent: sent, received: received, waiting: waiting);
}

/// "25 USDC on Monad · 0.05 MON on Monad", in the order the assets are offered; [none] for nothing.
String totalsWords(Map<WalletAsset, BigInt> totals, {String none = 'Nothing yet'}) {
  final parts = [
    for (final a in WalletAsset.all)
      if ((totals[a] ?? BigInt.zero) > BigInt.zero) a.amount(totals[a]!),
  ];
  return parts.isEmpty ? none : parts.join(' · ');
}

/// Raises the wallet's drawer over the chat with [friend].
Future<void> showWalletPanel(BuildContext context, WalletFriend friend, {List<ChatPayment> payments = const [], List<ChatRequest> requests = const [], Wallet? wallet}) {
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: context.tokens.sheetScrim,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (context, _, _) => WalletPanelScreen(friend: friend, payments: payments, requests: requests, wallet: wallet),
      transitionsBuilder: (context, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

/// The colours of the drawer's three actions: what each does, at a glance.
abstract final class _ActionColors {
  static const send = Color(0xFF2F80ED);
  static const request = Color(0xFF1FA971);
  static const share = Color(0xFFE39B2F);
  static const wallet = Color(0xFFE39B2F);
}

class WalletPanelScreen extends StatefulWidget implements UsagePage {
  const WalletPanelScreen({super.key, required this.friend, this.payments = const [], this.requests = const [], this.wallet, this.ledger});

  final WalletFriend friend;

  /// The payment and request cards in the chat, as the chat has them.
  final List<ChatPayment> payments;
  final List<ChatRequest> requests;

  /// For a test; the app's own otherwise.
  final Wallet? wallet;
  final Payments? ledger;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'wallet/friend';

  @override
  State<WalletPanelScreen> createState() => _WalletPanelScreenState();
}

class _WalletPanelScreenState extends State<WalletPanelScreen> with WidgetsBindingObserver, WalletAttending<WalletPanelScreen> {
  final Map<String, BigInt?> _holds = {};
  final Set<String> _asked = {};

  @override
  Wallet get wallet => widget.wallet ?? Wallet.instance;
  Payments get _ledger => widget.ledger ?? Payments.instance;

  @override
  void initState() {
    super.initState();
    _ledger.addListener(walletChanged);
    attendWallet();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = AppState.maybeOf(context);
      if (app != null && widget.ledger == null) _ledger.attach(app);
      // The chat's cards are looked up as the drawer opens, so its counts are what the chains say.
      for (final p in widget.payments) {
        unawaited(_ledger.check(p.card));
      }
    });
  }

  @override
  void dispose() {
    _ledger.removeListener(walletChanged);
    leaveWallet();
    super.dispose();
  }

  void _read(WalletAsset a) {
    if (!_asked.add(a.id)) return;
    unawaited(
      wallet.balance(a.chain, asset: a.native ? null : a).then((b) {
        if (mounted) setState(() => _holds[a.id] = b);
      }),
    );
  }

  void _refresh() {
    setState(() {
      _asked.clear();
      _holds.clear();
    });
  }

  /// Opens [page] over the drawer's chat: the drawer goes first, so the page is the chat's own.
  void _go(WidgetBuilder page) {
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
    unawaited(push<void>(nav.context, page));
  }

  Widget _face(Tokens t) => Container(
    width: t.lenOf('2.5rem'),
    height: t.lenOf('2.5rem'),
    decoration: BoxDecoration(shape: BoxShape.circle, color: _ActionColors.wallet.withValues(alpha: 0.16)),
    alignment: Alignment.center,
    child: AppIcon(LucideMore.wallet, size: 20, color: _ActionColors.wallet),
  );

  /// A card on the drawer's ground.
  Widget _card(Tokens t, List<Widget> children, {Key? key}) => Container(
    key: key,
    decoration: BoxDecoration(
      color: t.color('app-paper'),
      borderRadius: BorderRadius.circular(t.radius('lg')),
      border: Border.all(color: t.color('app-rule')),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            Container(
              height: 1,
              margin: EdgeInsetsDirectional.only(start: t.space(3) + t.lenOf('2.25rem')),
              color: t.color('app-rule'),
            ),
          children[i],
        ],
      ],
    ),
  );

  Widget _heading(Tokens t, String text, {Widget? lead, Widget? end}) => Padding(
    padding: EdgeInsetsDirectional.fromSTEB(t.space(1), t.space(4), t.space(1), t.space(2)),
    child: Row(
      children: [
        if (lead != null) ...[lead, SizedBox(width: t.space(2))],
        Expanded(
          child: Text(
            text,
            style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink-2')),
          ),
        ),
        ?end,
      ],
    ),
  );

  Widget _coinRow(Tokens t, WalletAsset a) {
    _read(a);
    final held = _holds[a.id];
    final amount = !_holds.containsKey(a.id) ? '…' : (held == null ? 'Couldn\'t read' : coinsAbout(held, places: a.places, most: a.places < 4 ? a.places : 4));
    return Padding(
      key: ValueKey('wallet-panel-balance-${a.id}'),
      padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(3)),
      child: Row(
        children: [
          CoinIcon(a, size: t.lenOf('2.25rem')),
          SizedBox(width: t.space(3)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.native ? a.symbol : a.label, style: pageText(t, t.fontSize('md'), weight: 'semibold')),
                Text(a.native ? '${a.chain.name}\'s own coin' : '${a.name} on ${a.chain.name}', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                amount,
                key: ValueKey('wallet-panel-held-${a.id}'),
                style: pageText(t, t.fontSize('md'), weight: 'semibold'),
              ),
              Text(a.symbol, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _action(Tokens t, {required Key key, required LucideIcon icon, required Color color, required String label, required VoidCallback onPressed}) => Expanded(
    child: GlacierPressable(
      key: key,
      onPressed: onPressed,
      semanticLabel: label,
      builder: (context, state) => Container(
        padding: EdgeInsets.symmetric(vertical: t.space(3)),
        decoration: BoxDecoration(
          color: t.color(state.pressed ? 'app-paper-3' : 'app-paper'),
          borderRadius: BorderRadius.circular(t.radius('lg')),
          border: Border.all(color: t.color('app-rule')),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: t.lenOf('2.5rem'),
              height: t.lenOf('2.5rem'),
              decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.15)),
              alignment: Alignment.center,
              child: AppIcon(icon, size: 19, color: color),
            ),
            SizedBox(height: t.space(2)),
            Text(
              label,
              textAlign: TextAlign.center,
              style: pageText(t, t.fontSize('sm'), weight: 'medium'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _tile(Tokens t, {required Key key, required LucideIcon icon, required Color color, required String title, required Map<WalletAsset, BigInt> totals}) {
    final shown = [
      for (final a in WalletAsset.all)
        if ((totals[a] ?? BigInt.zero) > BigInt.zero) a,
    ];
    return Expanded(
      child: Semantics(
        key: key,
        label: '$title: ${totalsWords(totals)}',
        container: true,
        child: Container(
          padding: EdgeInsets.all(t.space(3)),
          decoration: BoxDecoration(
            color: t.color('app-paper'),
            borderRadius: BorderRadius.circular(t.radius('lg')),
            border: Border.all(color: t.color('app-rule')),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppIcon(icon, size: 15, color: color),
                  SizedBox(width: t.space(1)),
                  Flexible(
                    child: Text(
                      title,
                      style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-2')),
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.space(2)),
              if (shown.isEmpty) Text('Nothing yet'.t, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
              for (final a in shown)
                Padding(
                  padding: EdgeInsets.only(top: t.space(1)),
                  child: Row(
                    children: [
                      CoinIcon(a, size: 18, badge: false),
                      SizedBox(width: t.space(2)),
                      Flexible(
                        child: Text(
                          '${coinsWords(totals[a]!, places: a.places)} ${a.symbol}',
                          style: pageText(t, t.fontSize('sm'), weight: 'semibold'),
                        ),
                      ),
                      if (!a.native) Text(' · ${a.chain.name}', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _requestRow(Tokens t, ChatRequest r) => Padding(
    key: ValueKey('wallet-panel-request-${r.card.id}'),
    padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(3)),
    child: Row(
      children: [
        CoinIcon(r.card.asset, size: t.lenOf('2.25rem')),
        SizedBox(width: t.space(3)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${widget.friend.name} asks for ${r.card.label}', style: pageText(t, t.fontSize('sm'), weight: 'semibold')),
              if (r.card.note.isNotEmpty) Text(r.card.note, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            ],
          ),
        ),
        SizedBox(width: t.space(2)),
        GlacierPressable(
          key: ValueKey('wallet-panel-pay-${r.card.id}'),
          onPressed: () {
            final nav = Navigator.of(context);
            if (nav.canPop()) nav.pop();
            openPayRequest(nav.context, widget.friend, r.card, wallet: widget.wallet);
          },
          semanticLabel: 'Pay ${r.card.label}',
          builder: (context, state) => Container(
            padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
            decoration: BoxDecoration(
              color: _ActionColors.send.withValues(alpha: state.pressed ? 0.8 : 1),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Pay'.t,
              style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: const Color(0xFFFFFFFF)),
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _connected(Tokens t, WcSessionView s) {
    final name = widget.friend.name;
    final totals = chatTotals(widget.payments, _ledger.stateOf);
    final open = [
      for (final r in widget.requests)
        if (!r.mine && !r.paid) r,
    ];
    final mineOpen = [
      for (final r in widget.requests)
        if (r.mine && !r.paid) r,
    ];
    return [
      Row(
        spacing: t.space(2),
        children: [
          _action(
            t,
            key: const ValueKey('wallet-panel-send'),
            icon: Lucide.send,
            color: _ActionColors.send,
            label: 'Send',
            onPressed: () => _go((_) => SendCoinsScreen(friend: widget.friend.id, name: name, address: widget.friend.address, write: widget.friend.write, wallet: widget.wallet)),
          ),
          _action(
            t,
            key: const ValueKey('wallet-panel-request'),
            icon: Lucide.arrowDown,
            color: _ActionColors.request,
            label: 'Request',
            onPressed: () => _go((_) => RequestCoinsScreen(name: name, write: widget.friend.write, wallet: widget.wallet)),
          ),
          _action(
            t,
            key: const ValueKey('wallet-panel-share'),
            icon: Lucide.keyRound,
            color: _ActionColors.share,
            label: 'My address',
            onPressed: () {
              final nav = Navigator.of(context);
              if (nav.canPop()) nav.pop();
              shareWalletAddress(nav.context, widget.friend, wallet: widget.wallet);
            },
          ),
        ],
      ),
      for (final c in wallet.chains) ...[
        _heading(t, c.name, lead: NetworkIcon(c, size: 16)),
        _card(t, [for (final a in wallet.assetsOn(c)) _coinRow(t, a)]),
      ],
      _heading(
        t,
        'With $name',
        end: totals.waiting == 0
            ? null
            : Text(
                totals.waiting == 1 ? '1 on its way' : '${totals.waiting} on their way',
                key: const ValueKey('wallet-panel-waiting'),
                style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
              ),
      ),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: t.space(2),
          children: [
            _tile(t, key: const ValueKey('wallet-panel-sent'), icon: Lucide.arrowUp, color: _ActionColors.send, title: 'You sent', totals: totals.sent),
            _tile(t, key: const ValueKey('wallet-panel-received'), icon: Lucide.arrowDown, color: _ActionColors.request, title: 'You received', totals: totals.received),
          ],
        ),
      ),
      if (open.isNotEmpty) ...[
        _heading(t, open.length == 1 ? '$name asks you for' : '$name asks you for ${open.length} payments'),
        _card(t, [for (final r in open) _requestRow(t, r)]),
      ],
      if (mineOpen.isNotEmpty)
        Padding(
          key: const ValueKey('wallet-panel-mine-open'),
          padding: EdgeInsetsDirectional.fromSTEB(t.space(1), t.space(3), t.space(1), 0),
          child: Row(
            children: [
              AppIcon(Lucide.clock, size: 14, color: t.color('app-ink-3')),
              SizedBox(width: t.space(2)),
              Expanded(
                child: Text(
                  mineOpen.length == 1 ? 'You asked for ${mineOpen.single.card.label}. Not paid yet.' : 'You have ${mineOpen.length} requests not yet paid.',
                  style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
                ),
              ),
            ],
          ),
        ),
      SizedBox(height: t.space(4)),
      Row(
        children: [
          GlacierPressable(
            key: const ValueKey('wallet-panel-manage'),
            onPressed: () => _go((_) => WalletScreen(wallet: widget.wallet)),
            semanticLabel: 'Wallet settings',
            builder: (context, state) => Padding(
              padding: EdgeInsets.symmetric(horizontal: t.space(1), vertical: t.space(2)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(LucideMore.settings, size: 15, color: t.color('app-ink-2')),
                  SizedBox(width: t.space(2)),
                  Text(
                    'Wallet settings'.t,
                    style: pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink-2')),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          IconTap(key: const ValueKey('wallet-panel-refresh'), icon: Lucide.refreshCw, label: 'Read the balances again', size: 16, onPressed: _refresh),
        ],
      ),
    ];
  }

  List<Widget> _notConnected(Tokens t) => [
    Container(
      padding: EdgeInsets.all(t.space(4)),
      decoration: BoxDecoration(
        color: t.color('app-paper'),
        borderRadius: BorderRadius.circular(t.radius('lg')),
        border: Border.all(color: t.color('app-rule')),
      ),
      child: Column(
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, spacing: t.space(2), children: [for (final a in WalletAsset.all) CoinIcon(a, size: 30)]),
          SizedBox(height: t.space(3)),
          Text(
            'Send MON and USDC on Monad to ${widget.friend.name}, ask for it, and see what you hold. Connect a wallet you already have, like MetaMask.',
            textAlign: TextAlign.center,
            style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4),
          ),
          SizedBox(height: t.space(3)),
          GlacierPressable(
            key: const ValueKey('wallet-panel-connect'),
            onPressed: () => _go((_) => WalletScreen(wallet: widget.wallet)),
            semanticLabel: 'Connect a wallet',
            builder: (context, state) => Container(
              padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2) + 2),
              decoration: BoxDecoration(
                color: _ActionColors.wallet.withValues(alpha: state.pressed ? 0.8 : 1),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Connect a wallet'.t,
                style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: const Color(0xFFFFFFFF)),
              ),
            ),
          ),
        ],
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pad = MediaQuery.paddingOf(context);
    final ready = wallet.ready;
    final name = wallet.usingOwn ? 'Uplink wallet'.t : wallet.walletName;
    final first = wallet.chains.isEmpty ? null : wallet.addressOn(wallet.chains.first);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(3), pad.top + t.space(6), t.space(3), pad.bottom + t.space(3)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: t.lenOf('30rem')),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(t.radius('xl')),
            child: ColoredBox(
              color: t.color('app-paper-2'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DrawerHead(
                    title: 'Wallet'.t,
                    subtitle: !ready ? 'Not connected'.t : '$name${first == null ? '' : ' · ${shortAddress(first)}'}',
                    face: _face(t),
                    closeKey: const ValueKey('wallet-panel-close'),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: EdgeInsets.fromLTRB(t.space(3), t.space(3), t.space(3), t.space(4)),
                      children: [if (!wallet.loaded) const SizedBox.shrink() else if (!ready) ..._notConnected(t) else ..._connected(t, (name: name))],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the drawer needs to know of the session.
typedef WcSessionView = ({String name});
