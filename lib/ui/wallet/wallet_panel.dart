/// The wallet's panel, opened from the wallet in a chat's message bar (Matt, 2026-11-28: "I'd like to have a physical
/// wallet icon in the chatbar that shows stats like balances send request etc"). Everything the wallet does in a chat
/// is a press away from here:
///
/// - **Balances**: what the connected wallet holds of each asset, network by network, each named with its network
///   ("USDC on Monad"), read from the chains as the panel opens.
/// - **With this friend**: what has gone each way in this chat, by asset, counted from the payment cards the chain
///   confirmed, with how many are still on their way; and the friend's requests still to be paid.
/// - **Send**, **Request** and **Share my address**, and the wallet's own page.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../app_state.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../wallet/chains.dart';
import '../../wallet/pay_card.dart';
import '../../wallet/payments.dart';
import '../../wallet/wallet.dart';
import '../common.dart';
import 'wallet_cards.dart';
import 'wallet_request.dart';
import 'wallet_screen.dart';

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

/// "25 USDC on Monad · 0.05 ETH on Ethereum", in the order the assets are offered; [none] for nothing.
String totalsWords(Map<WalletAsset, BigInt> totals, {String none = 'Nothing yet'}) {
  final parts = [for (final a in WalletAsset.all) if ((totals[a] ?? BigInt.zero) > BigInt.zero) a.amount(totals[a]!)];
  return parts.isEmpty ? none : parts.join(' · ');
}

class WalletPanelScreen extends StatefulWidget {
  const WalletPanelScreen({super.key, required this.friend, this.payments = const [], this.requests = const [], this.wallet, this.ledger});

  final WalletFriend friend;

  /// The payment and request cards in the chat, as the chat has them.
  final List<ChatPayment> payments;
  final List<ChatRequest> requests;

  /// For a test; the app's own otherwise.
  final Wallet? wallet;
  final Payments? ledger;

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
      // The chat's cards are looked up as the panel opens, so its counts are what the chains say.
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
    unawaited(wallet.balance(a.chain, asset: a.native ? null : a).then((b) {
      if (mounted) setState(() => _holds[a.id] = b);
    }));
  }

  void _refresh() {
    setState(() {
      _asked.clear();
      _holds.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final gap = SizedBox(height: t.space(5));
    final s = wallet.session;
    final name = widget.friend.name;
    final totals = chatTotals(widget.payments, _ledger.stateOf);
    final open = [for (final r in widget.requests) if (!r.mine && !r.paid) r];
    final mineOpen = [for (final r in widget.requests) if (r.mine && !r.paid) r];
    final mono = pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), mono: true);
    return GhostPage(
      title: 'Wallet',
      actions: [if (s != null) IconTap(key: const ValueKey('wallet-panel-refresh'), icon: Lucide.refreshCw, label: 'Read the balances again', onPressed: _refresh)],
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: LayoutBuilder(builder: (context, box) {
          final side = math.max(t.space(4), (box.maxWidth - 640) / 2);
          return ListView(padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(8) + MediaQuery.paddingOf(context).bottom), children: [
            if (!wallet.loaded)
              const SizedBox.shrink()
            else if (s == null) ...[
              PaneSection(
                title: 'Your wallet',
                description: Text('Connect a wallet you already have to send ETH, MON and USDC to $name, ask for it, and see what you hold.'),
                children: [
                  SettingRow(key: const ValueKey('wallet-panel-connect'), icon: AppIcon(LucideMore.wallet, size: 18), label: 'Connect a wallet', onPress: () => push<void>(context, (_) => WalletScreen(wallet: widget.wallet))),
                ],
              ),
            ] else ...[
              // What the wallet holds, network by network.
              for (final c in wallet.chains) ...[
                PaneSection(
                  title: 'On ${c.name}',
                  footer: c == wallet.chains.first ? Text('${s.peer.name} · ${EthAddress.short(wallet.addressOn(c)!)}', style: mono) : null,
                  children: [
                    for (final a in WalletAsset.on(c))
                      Builder(builder: (context) {
                        _read(a);
                        final held = _holds[a.id];
                        return SettingRow(
                          key: ValueKey('wallet-panel-balance-${a.id}'),
                          icon: AppIcon(a.native ? Lucide.circleDot : LucideMore.circleDollarSign, size: 18),
                          label: a.native ? a.symbol : a.label,
                          value: Text(
                            !_holds.containsKey(a.id) ? '…' : (held == null ? 'Couldn\'t read' : coinsAbout(held, places: a.places, most: a.places < 4 ? a.places : 4)),
                            key: ValueKey('wallet-panel-held-${a.id}'),
                          ),
                        );
                      }),
                  ],
                ),
                SizedBox(height: t.space(3)),
              ],
              SizedBox(height: t.space(2)),
              PaneSection(
                title: 'With $name',
                footer: totals.waiting == 0 ? null : Text(totals.waiting == 1 ? 'One more transfer is still on its way.' : '${totals.waiting} more transfers are still on their way.', key: const ValueKey('wallet-panel-waiting')),
                children: [
                  SettingRow(key: const ValueKey('wallet-panel-sent'), icon: AppIcon(Lucide.arrowUp, size: 18), label: 'You sent', hint: Text(totalsWords(totals.sent), key: const ValueKey('wallet-panel-sent-words'))),
                  SettingRow(key: const ValueKey('wallet-panel-received'), icon: AppIcon(Lucide.arrowDown, size: 18), label: 'You received', hint: Text(totalsWords(totals.received), key: const ValueKey('wallet-panel-received-words'))),
                  for (final r in open)
                    SettingRow(
                      key: ValueKey('wallet-panel-request-${r.card.id}'),
                      icon: AppIcon(LucideMore.messageCircle, size: 18),
                      label: '$name asks for ${r.card.label}',
                      hint: r.card.note.isEmpty ? null : Text(r.card.note),
                      value: const Tr('Pay'),
                      onPress: () => openPayRequest(context, widget.friend, r.card, wallet: widget.wallet),
                    ),
                  if (mineOpen.isNotEmpty)
                    SettingRow(
                      key: const ValueKey('wallet-panel-mine-open'),
                      icon: AppIcon(Lucide.clock, size: 18),
                      label: mineOpen.length == 1 ? 'You asked for ${mineOpen.single.card.label}' : 'You have ${mineOpen.length} requests not yet paid',
                      hint: const Tr('Not paid yet.'),
                    ),
                ],
              ),
              gap,
              PaneSection(children: [
                SettingRow(key: const ValueKey('wallet-panel-send'), icon: AppIcon(Lucide.send, size: 18), label: 'Send to $name', hint: const Tr('ETH, MON or USDC, from your wallet'), onPress: () => openSendCoins(context, widget.friend, wallet: widget.wallet)),
                SettingRow(
                  key: const ValueKey('wallet-panel-request'),
                  icon: AppIcon(Lucide.arrowDown, size: 18),
                  label: 'Request from $name',
                  hint: const Tr('A card in the chat they pay with a press'),
                  onPress: () => push<void>(context, (_) => RequestCoinsScreen(name: name, write: widget.friend.write, wallet: widget.wallet)),
                ),
                SettingRow(key: const ValueKey('wallet-panel-share'), icon: AppIcon(Lucide.keyRound, size: 18), label: 'Share my address', hint: Text('So $name can send to you'), onPress: () => shareWalletAddress(context, widget.friend, wallet: widget.wallet)),
                SettingRow(key: const ValueKey('wallet-panel-manage'), icon: AppIcon(LucideMore.wallet, size: 18), label: 'Wallet settings', hint: Text('${s.peer.name}, how to receive, disconnect'), onPress: () => push<void>(context, (_) => WalletScreen(wallet: widget.wallet))),
              ]),
            ],
          ]);
        }),
      ),
    );
  }
}
