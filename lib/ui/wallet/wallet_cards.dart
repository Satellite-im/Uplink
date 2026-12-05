/// The Wallet plugin's three messages, drawn as cards in a conversation with a friend, and what the conversation's +
/// offers for them (lib/wallet/pay_card.dart is how each is carried as words; Matt, 2026-11-28: "the ability to send
/// crypto between friends within the app").
///
/// - **A payment** says coins were sent only once the chain shows that transfer ([Payments]). Until then it says where
///   it stands, and it never takes the message's word for it: who wrote the message and what the chain holds are the
///   whole of what it says. A press offers the transfer's own page on the chain's explorer.
/// - **An address** a friend shared is remembered as theirs ([WalletBook]), and a press sends to it. One's own is
///   remembered as one's own.
/// - **An ask** for an address is answered with a press, which shares the connected wallet's address.
///
/// With the plugin not added the cards are still drawn, as what the friend says and no more: nothing is asked of any
/// chain, and a line says the plugin would check it.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../app_state.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../kit/settings_type.dart';
import '../../plugins/registry.dart';
import '../../plugins/wallet.dart';
import '../../sms.dart' show Message, Sms;
import '../../wallet/chains.dart' show shortAddress;
import '../../wallet/pay_card.dart';
import '../../wallet/payments.dart';
import '../../wallet/wallet.dart';
import '../common.dart';
import 'coin_icon.dart';
import 'wallet_screen.dart';
import 'wallet_request.dart';
import 'wallet_send.dart';
import '../../store_build.dart';

/// Whether the Wallet plugin is added on this device.
bool walletOn(BuildContext context) {
  final app = AppState.maybeOf(context);
  final registry = PluginRegistry.instance;
  final plugin = registry.plugins.whereType<WalletPlugin>().firstOrNull;
  return app != null && plugin != null && registry.isOn(plugin, AppStore(app));
}

/// The friend a conversation is with, as the wallet's cards and pages need them: their Uplink id, what they are
/// called here, the conversation's address ("@maya"), and how words are sent into it.
typedef WalletFriend = ({String id, String name, String address, Future<bool> Function(String words) write});

/// What the conversation's + offers for the wallet, with the plugin added: sending coins, and sharing one's address.
List<Choice> walletChoices(BuildContext context, WalletFriend friend, {Wallet? wallet}) {
  if (!walletOn(context)) return const [];
  return [
    Choice('Send coins', LucideMore.circleDollarSign, () => openSendCoins(context, friend, wallet: wallet), hint: 'ETH, MON, SOL or USDC, from your own wallet'),
    Choice('Request coins', Lucide.arrowDown, () => unawaited(push<void>(context, (_) => RequestCoinsScreen(name: friend.name, write: friend.write, wallet: wallet))), hint: 'A card ${friend.name} pays with a press'),
    Choice('Share my wallet address', Lucide.keyRound, () => shareWalletAddress(context, friend, wallet: wallet), hint: 'So ${friend.name} can send coins to you'),
  ];
}

/// Opens the page that pays [request], a friend's: its asset, amount and address filled in.
void openPayRequest(BuildContext context, WalletFriend friend, WalletRequest request, {Wallet? wallet}) {
  unawaited(push<void>(context, (_) => SendCoinsScreen(friend: friend.id, name: friend.name, address: friend.address, write: friend.write, wallet: wallet, paying: request)));
}

/// Opens the page coins are sent from.
void openSendCoins(BuildContext context, WalletFriend friend, {Wallet? wallet}) {
  unawaited(push<void>(context, (_) => SendCoinsScreen(friend: friend.id, name: friend.name, address: friend.address, write: friend.write, wallet: wallet)));
}

/// Shares the connected wallet's address with [friend], asked once more with the address in full: an address, once
/// told, shows whoever has it what that address holds and has done. With no wallet connected, the wallet's page.
void shareWalletAddress(BuildContext context, WalletFriend friend, {Wallet? wallet}) {
  final w = wallet ?? Wallet.instance;
  // The book is given where it keeps what it learns before it learns anything, or the first thing shared would be
  // forgotten as it is given one later.
  final app = AppState.maybeOf(context);
  if (app != null) WalletBook.instance.attach(app);
  unawaited(w.load().then((_) {
    if (!context.mounted) return;
    final card = w.shareable;
    if (card == null) {
      unawaited(push<void>(context, (_) => WalletScreen(wallet: wallet)));
      toast(context, 'Connect a wallet first, then share its address.');
      return;
    }
    showChoices(context, title: 'Share ${card.shown} with ${friend.name}? Anyone who has an address can see what it holds and every transfer it has made.', choices: [
      Choice('Share my address', Lucide.keyRound, () {
        unawaited(() async {
          var sent = false;
          try {
            sent = await friend.write(card.words);
          } catch (_) {}
          if (sent) card.addresses.forEach(WalletBook.instance.shared);
          if (context.mounted) toast(context, sent ? 'Shared your wallet address with ${friend.name}' : 'Couldn\'t share it. Check your connection and try again.');
        }());
      }),
    ]);
  }));
}

/// [m] as one of the wallet's cards, drawn; null for every other message. [msgs] is the conversation newest first and
/// [i] where [m] is in it, so a payment card repeated further down the page says it is a repeat. [line] draws it as
/// one line of words instead (Dial-Up's transcript).
Widget? walletCardFor(BuildContext context, Message m, WalletFriend friend, List<Message> msgs, int i, {double maxWidth = 320, VoidCallback? onLongPress, Widget Function(String words)? line}) {
  // No wallet in the App Store build (lib/store_build.dart): a card a friend sent elsewhere is its words.
  if (StoreBuild.on || m.notice != null || m.attachments.isNotEmpty || !walletCardLike(m.body)) return null;
  final on = walletOn(context);
  final paid = WalletPayment.of(m.body);
  if (paid != null) {
    final mark = '"tx":"${paid.tx}"';
    return WalletPaymentCard(
      key: ValueKey('wallet-paid-${m.key}'),
      card: paid,
      mine: m.outgoing,
      name: friend.name,
      checks: on && Sms.ownNetwork,
      repeat: msgs.skip(i + 1).any((o) => o.body.contains(mark)),
      maxWidth: maxWidth,
      onLongPress: onLongPress,
      line: line,
    );
  }
  final shared = WalletAddress.of(m.body);
  if (shared != null) {
    return WalletAddressCard(
      key: ValueKey('wallet-address-${m.key}'),
      card: shared,
      mine: m.outgoing,
      friend: friend,
      at: m.date.millisecondsSinceEpoch,
      on: on,
      maxWidth: maxWidth,
      onLongPress: onLongPress,
      line: line,
    );
  }
  final asked = WalletRequest.of(m.body);
  if (asked != null) {
    // Paid where a payment naming it is further down the page (newer), from the other side.
    final paid = msgs.take(i).any((o) => o.outgoing != m.outgoing && WalletPayment.of(o.body)?.request == asked.id);
    return WalletRequestCard(key: ValueKey('wallet-request-${m.key}'), card: asked, mine: m.outgoing, friend: friend, paid: paid, on: on, maxWidth: maxWidth, onLongPress: onLongPress, line: line);
  }
  if (WalletAsk.of(m.body) != null) {
    return WalletAskCard(key: ValueKey('wallet-ask-${m.key}'), mine: m.outgoing, friend: friend, on: on, maxWidth: maxWidth, onLongPress: onLongPress, line: line);
  }
  return null;
}

/// A card's frame: an icon, a headline, a line under it, drawn as the souls card is (lib/ui/souls_send.dart).
class _CardBox extends StatelessWidget {
  const _CardBox({required this.icon, required this.title, this.line, this.after, this.real = true, this.maxWidth = 320, this.onPress, this.onLongPress, this.mono = false, this.art});
  final LucideIcon icon;

  /// Drawn in [icon]'s place: a coin's own face.
  final Widget? art;
  final String title;
  final String? line;

  /// One more line under [line], in the page's own face whatever [mono] says.
  final String? after;

  /// Drawn in full ink: what it says is settled. Faint otherwise.
  final bool real;
  final double maxWidth;
  final VoidCallback? onPress;
  final VoidCallback? onLongPress;

  /// The line under the headline is an address: drawn in the fixed-width face.
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final box = Container(
      constraints: BoxConstraints(maxWidth: math.min(maxWidth, t.lenOf('22rem'))),
      padding: EdgeInsets.all(t.space(3)),
      decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('lg')), border: Border.all(color: t.color('app-rule'))),
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: art == null ? AppIcon(icon, size: 20, color: t.color(real ? 'app-ink' : 'app-ink-3')) : Opacity(opacity: real ? 1 : 0.55, child: art)),
        SizedBox(width: t.space(art == null ? 2 : 3)),
        Flexible(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color(real ? 'app-ink' : 'app-ink-2'), height: 1.3)),
            if (line != null) ...[
              SizedBox(height: t.space(1)),
              Text(line!, style: pageText(t, t.fontSize('sm'), color: t.color(real ? 'app-ink-2' : 'app-ink-3'), height: 1.4, mono: mono)),
            ],
            if (after != null) ...[
              SizedBox(height: t.space(1)),
              Text(after!, style: pageText(t, t.fontSize('sm'), color: t.color(real ? 'app-ink-2' : 'app-ink-3'), height: 1.4)),
            ],
          ]),
        ),
      ]),
    );
    return Semantics(
      label: [title, ?line, ?after].join('. '),
      button: onPress != null,
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onPress, onLongPress: onLongPress, onSecondaryTap: onLongPress, child: box),
    );
  }
}

/// What a payment card says, by where it stands: its headline, and the line under it (null for none). [mine]: this
/// account wrote the message. [checks]: the Wallet plugin is added, so the chain is asked. [repeat]: the same transfer
/// is on a message further up, so this one says nothing new.
({String title, String? line}) paymentCardWords(WalletPayment card, PaymentState state, {required bool mine, required String name, bool checks = true, bool repeat = false}) {
  final n = card.label, on = card.chain.name;
  if (repeat) return (title: 'Payment card, repeated', line: 'The same transfer as the card above. Nothing more was sent.');
  if (!checks) return (title: mine ? 'You wrote that you sent $name $n' : '$name says $n was sent to you', line: 'Not checked. Add the Wallet plugin and it is looked up on $on.');
  return switch (state) {
    PaymentState.confirmed => (title: mine ? 'You sent $name $n' : '$name sent you $n', line: card.note.isEmpty ? 'Confirmed on $on.' : card.note),
    PaymentState.pending => (title: mine ? '$n to $name' : '$n from $name', line: 'On its way. Waiting for $on to confirm it.'),
    PaymentState.unknown => (title: mine ? '$n to $name' : '$n from $name', line: 'Not confirmed yet. Checking with $on.'),
    PaymentState.failed => (title: 'Not sent', line: 'This transfer failed on $on. No coins moved.'),
    PaymentState.unmatched => (
        title: 'Not confirmed',
        line: mine ? 'This says you sent $name $n, but the transfer on $on doesn\'t show that. Look at it on ${card.chain.explorerName}.' : 'This says $name sent you $n, but the transfer on $on doesn\'t show that. Look at it on ${card.chain.explorerName} before counting on it.'
      ),
    PaymentState.missing => (title: 'Not confirmed', line: mine ? 'This says you sent $name $n, but $on has no such transfer.' : 'This says $name sent you $n, but $on has no such transfer.'),
  };
}

/// A message that is a payment card ([WalletPayment.of]), drawn as one.
class WalletPaymentCard extends StatefulWidget {
  const WalletPaymentCard({super.key, required this.card, required this.mine, required this.name, this.checks = true, this.repeat = false, this.maxWidth = 320, this.onLongPress, this.line, this.payments, this.open});
  final WalletPayment card;
  final bool mine;
  final String name;
  final bool checks;
  final bool repeat;
  final double maxWidth;
  final VoidCallback? onLongPress;
  final Widget Function(String words)? line;

  /// For a test; the app's own otherwise.
  final Payments? payments;
  final Future<bool> Function(String url)? open;

  @override
  State<WalletPaymentCard> createState() => _WalletPaymentCardState();
}

class _WalletPaymentCardState extends State<WalletPaymentCard> {
  Payments get _payments => widget.payments ?? Payments.instance;
  Timer? _again;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didUpdateWidget(WalletPaymentCard old) {
    super.didUpdateWidget(old);
    if (old.card.claim != widget.card.claim || old.checks != widget.checks || old.repeat != widget.repeat) _check();
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  /// Asks the chain about this card where there is more to learn, and again a little later while there still is: a
  /// card on screen follows its transfer from sent to confirmed by itself.
  Future<void> _check() async {
    _again?.cancel();
    if (!mounted || !widget.checks || widget.repeat) return;
    final app = AppState.maybeOf(context);
    if (app != null && widget.payments == null) _payments.attach(app);
    if (_payments.settled(widget.card)) return;
    await _payments.check(widget.card);
    if (!mounted || _payments.settled(widget.card)) return;
    final wait = _payments.againAfter(widget.card);
    _again = Timer(wait < const Duration(seconds: 4) ? const Duration(seconds: 4) : wait, _check);
  }

  void _menu() {
    final c = widget.card;
    showChoices(context, title: '${c.label}, to ${c.to}', choices: [
      Choice('Look at it on ${c.chain.explorerName}', Lucide.externalLink, () => unawaited((widget.open ?? Sms.instance.openLink)(c.chain.txPage(c.tx))), hint: 'In your browser'),
      Choice('Copy the transfer\'s hash', Lucide.copy, () => walletCopy(context, c.tx, 'Hash copied')),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _payments,
      builder: (context, _) {
        final state = _payments.stateOf(widget.card);
        final words = paymentCardWords(widget.card, state, mine: widget.mine, name: widget.name, checks: widget.checks, repeat: widget.repeat);
        final draw = widget.line;
        if (draw != null) return draw(words.line == null ? '${words.title}.' : '${words.title}. ${words.line}');
        return _CardBox(
          icon: state == PaymentState.failed ? Lucide.circleX : (state == PaymentState.confirmed && widget.checks && !widget.repeat ? Lucide.circleCheck : LucideMore.circleDollarSign),
          title: words.title,
          line: words.line,
          real: state == PaymentState.confirmed && widget.checks && !widget.repeat,
          art: state == PaymentState.failed ? null : CoinIcon(widget.card.asset, size: 26),
          maxWidth: widget.maxWidth,
          onPress: _menu,
          onLongPress: widget.onLongPress,
        );
      },
    );
  }
}

/// A message that is an address card ([WalletAddress.of]), drawn as one. A friend's is remembered as theirs as it is
/// drawn, one's own as one's own.
class WalletAddressCard extends StatefulWidget {
  const WalletAddressCard({super.key, required this.card, required this.mine, required this.friend, required this.at, this.on = true, this.maxWidth = 320, this.onLongPress, this.line, this.book, this.wallet});
  final WalletAddress card;
  final bool mine;
  final WalletFriend friend;

  /// When the message was written, ms since 1970: the newest card a friend sent is their address.
  final int at;

  /// The Wallet plugin is added: a press offers sending.
  final bool on;
  final double maxWidth;
  final VoidCallback? onLongPress;
  final Widget Function(String words)? line;
  final WalletBook? book;
  final Wallet? wallet;

  @override
  State<WalletAddressCard> createState() => _WalletAddressCardState();
}

class _WalletAddressCardState extends State<WalletAddressCard> {
  WalletBook get _book => widget.book ?? WalletBook.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _learn());
  }

  @override
  void didUpdateWidget(WalletAddressCard old) {
    super.didUpdateWidget(old);
    if (old.card != widget.card || old.at != widget.at) _learn();
  }

  void _learn() {
    if (!mounted) return;
    final app = AppState.maybeOf(context);
    if (app != null && widget.book == null) _book.attach(app);
    widget.mine ? widget.card.addresses.forEach(_book.shared) : _book.learn(widget.friend.id, widget.card, widget.at);
  }

  void _menu() {
    final c = widget.card;
    showChoices(context, title: c.shown, choices: [
      if (!widget.mine && widget.on) Choice('Send coins to ${widget.friend.name}', LucideMore.circleDollarSign, () => openSendCoins(context, widget.friend, wallet: widget.wallet), hint: c.receiveWords),
      if (c.address.isNotEmpty) Choice(c.solana.isEmpty ? 'Copy the address' : 'Copy the Ethereum, Monad and Base address', Lucide.copy, () => walletCopy(context, c.address, 'Address copied')),
      if (c.solana.isNotEmpty) Choice(c.address.isEmpty ? 'Copy the address' : 'Copy the Solana address', Lucide.copy, () => walletCopy(context, c.solana, 'Address copied')),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    final title = widget.mine ? 'You shared your wallet address' : '${widget.friend.name}\'s wallet address';
    final draw = widget.line;
    if (draw != null) return draw('$title: ${c.shown}. Receives ${c.receiveWords}.');
    return _CardBox(
      icon: Lucide.keyRound,
      title: title,
      line: c.address.isEmpty ? c.solana : (c.solana.isEmpty ? c.address : '${c.address}\n${c.solana}'),
      after: 'Receives ${c.receiveWords}',
      maxWidth: widget.maxWidth,
      onPress: _menu,
      onLongPress: widget.onLongPress,
      mono: true,
    );
  }
}

/// A message that asks for a wallet address ([WalletAsk.of]), drawn as a card that answers with a press.
class WalletAskCard extends StatelessWidget {
  const WalletAskCard({super.key, required this.mine, required this.friend, this.on = true, this.maxWidth = 320, this.onLongPress, this.line, this.wallet});
  final bool mine;
  final WalletFriend friend;
  final bool on;
  final double maxWidth;
  final VoidCallback? onLongPress;
  final Widget Function(String words)? line;
  final Wallet? wallet;

  @override
  Widget build(BuildContext context) {
    final name = friend.name;
    final title = mine ? 'You asked $name for a wallet address' : '$name asked for your wallet address';
    final under = mine ? 'When $name shares one, you can send.' : (on ? 'So $name can send you coins. Press to share yours.' : 'So $name can send you coins. Add the Wallet plugin in Settings › Plugins to answer.');
    final draw = line;
    if (draw != null) return draw('$title. $under');
    return _CardBox(
      icon: Lucide.messageCircleQuestionMark,
      title: title,
      line: under,
      maxWidth: maxWidth,
      onPress: mine || !on ? null : () => shareWalletAddress(context, friend, wallet: wallet),
      onLongPress: onLongPress,
    );
  }
}

/// A message that asks for an amount ([WalletRequest.of]), drawn as a card a press pays.
class WalletRequestCard extends StatelessWidget {
  const WalletRequestCard({super.key, required this.card, required this.mine, required this.friend, this.paid = false, this.on = true, this.maxWidth = 320, this.onLongPress, this.line, this.wallet});
  final WalletRequest card;
  final bool mine;
  final WalletFriend friend;

  /// A payment of it is in the chat.
  final bool paid;
  final bool on;
  final double maxWidth;
  final VoidCallback? onLongPress;
  final Widget Function(String words)? line;
  final Wallet? wallet;

  @override
  Widget build(BuildContext context) {
    final name = friend.name;
    final title = mine ? 'You asked $name for ${card.label}' : '$name asks for ${card.label}';
    final under = paid
        ? (mine ? 'Paid. $name\'s payment is in the chat below.' : 'Paid. Your payment is in the chat below.')
        : (mine
            ? 'To your address on ${card.asset.chain.name}. Not paid yet.'
            : (on ? 'To ${shortAddress(card.to)} on ${card.asset.chain.name}. Press to pay: your wallet asks you first.' : 'Add the Wallet plugin in Settings › Plugins to pay it.'));
    final draw = line;
    if (draw != null) return draw('$title. ${card.note.isEmpty ? '' : '${card.note}. '}$under');
    return _CardBox(
      icon: paid ? Lucide.circleCheck : LucideMore.wallet,
      art: CoinIcon(card.asset, size: 26),
      title: title,
      line: card.note.isEmpty ? under : card.note,
      after: card.note.isEmpty ? null : under,
      real: paid || !mine,
      maxWidth: maxWidth,
      onPress: mine || paid || !on ? null : () => openPayRequest(context, friend, card, wallet: wallet),
      onLongPress: onLongPress,
    );
  }
}
