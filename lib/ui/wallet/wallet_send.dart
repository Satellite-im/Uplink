/// Sending coins to a friend from a chat with them (Matt, 2026-11-28: "the ability to send crypto between friends
/// within the app"; "Support Monad and Ethereum sends"): the page it is done from. The transfer itself is asked of the
/// person's own wallet (lib/wallet/wallet.dart); the card that says so is lib/ui/wallet/wallet_cards.dart.
///
/// The page goes one way. It needs a wallet connected here, and the friend's address, which only the friend gives
/// (an address card in this chat: lib/wallet/pay_card.dart): with neither it offers the way to each. Then a chain the
/// friend's address is good on and this wallet has an account on, an amount, and a note. Send asks once more with the
/// amount, the name and the whole address, since coins sent can't be taken back; then the wallet is asked, and the
/// page waits while the person approves it there. Approved, the card is written into the chat and the page closes.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show FilteringTextInputFormatter, HapticFeedback, TextCapitalization, TextInputType;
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
import 'wallet_screen.dart';

class SendCoinsScreen extends StatefulWidget {
  const SendCoinsScreen({super.key, required this.friend, required this.name, required this.address, required this.write, this.wallet, this.book});

  /// The friend's Uplink id, which their address is kept under, what they are called here, and the conversation with
  /// them ("@maya").
  final String friend;
  final String name;
  final String address;

  /// Sends words into the conversation; true where they went.
  final Future<bool> Function(String words) write;

  /// For a test; the app's own otherwise.
  final Wallet? wallet;
  final WalletBook? book;

  @override
  State<SendCoinsScreen> createState() => _SendCoinsScreenState();
}

class _SendCoinsScreenState extends State<SendCoinsScreen> with WidgetsBindingObserver, WalletAttending<SendCoinsScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  WalletChain? _chosen;
  bool _sending = false;
  bool _asking = false;

  /// Why the last try didn't go, under Send until something is changed. [_unsure]: the wallet was asked and nothing
  /// was heard, so it is not known whether coins went.
  String? _problem;
  bool _unsure = false;

  /// The request this page last opened the wallet for, so it is opened once a request and not at every redraw.
  int? _openedFor;
  final Map<int, BigInt?> _holds = {};

  @override
  Wallet get wallet => widget.wallet ?? Wallet.instance;
  WalletBook get _book => widget.book ?? WalletBook.instance;

  @override
  void initState() {
    super.initState();
    _amount.addListener(_typed);
    _note.addListener(_typed);
    _book.addListener(walletChanged);
    attendWallet();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppState.maybeOf(context);
    if (app != null && widget.book == null) _book.attach(app);
  }

  @override
  void dispose() {
    _book.removeListener(walletChanged);
    leaveWallet();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _typed() {
    if (!mounted) return;
    setState(() {
      // Something was changed: what was said of the last try is about another sending.
      if (!_sending) {
        _problem = null;
        _unsure = false;
      }
    });
  }

  @override
  void walletChanged() {
    if (!mounted) return;
    // On a phone the wallet is another app: brought to the front once the request has reached the relay.
    final id = wallet.asking;
    if (_sending && id != null && id != _openedFor) {
      _openedFor = id;
      unawaited(wallet.openWallet());
    }
    setState(() {});
  }

  WalletAddress? get _theirs => _book.of(widget.friend)?.card;

  /// The chains coins can go on: where the friend's address is good and this wallet has an account.
  List<WalletChain> get _chains {
    final theirs = _theirs;
    return theirs == null ? const [] : [for (final c in wallet.chains) if (theirs.goodOn(c)) c];
  }

  WalletChain? get _chain {
    final all = _chains;
    return all.contains(_chosen) ? _chosen : all.firstOrNull;
  }

  BigInt? get _value => parseCoins(_amount.text);

  void _readBalance(WalletChain chain) {
    if (_holds.containsKey(chain.id)) return;
    _holds[chain.id] = null;
    unawaited(wallet.balance(chain).then((b) {
      if (!mounted || b == null) return;
      setState(() => _holds[chain.id] = b);
    }));
  }

  /// Why Send can't be pressed yet, in words under it; null where it can.
  String? get _why {
    final chain = _chain, v = _value;
    if (chain == null) return 'Choose a chain.';
    if (_amount.text.trim().isEmpty) return 'Say how much to send.';
    if (v == null) return 'That isn\'t an amount. Write it like 0.05.';
    if (v <= BigInt.zero) return 'Say how much to send.';
    final holds = _holds[chain.id];
    if (holds != null && v > holds) return 'Your wallet holds about ${coinsAbout(holds)} ${chain.symbol} on ${chain.name}.';
    return null;
  }

  void _ask() {
    final chain = _chain, v = _value, theirs = _theirs;
    if (_why != null || chain == null || v == null || theirs == null || _sending) return;
    // Asked once more, with the amount, the name and the whole address: coins sent are the friend's from then on.
    showChoices(context, title: 'Send ${coinsOf(v, chain)} to ${widget.name} on ${chain.name}? It goes to ${theirs.address} and can\'t be taken back.', choices: [
      Choice('Send ${coinsOf(v, chain)}', Lucide.send, () => unawaited(_send(chain, v, theirs.address))),
    ]);
  }

  Future<void> _send(WalletChain chain, BigInt value, String to) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _problem = null;
      _unsure = false;
    });
    final note = WalletPayment.tidyNote(_note.text);
    try {
      final hash = await wallet.send(chain: chain, to: to, value: value, address: widget.address, note: note);
      final card = WalletPayment(chain: chain, value: value, to: to, tx: hash, note: note);
      var written = false;
      try {
        written = await widget.write(card.words);
      } catch (_) {}
      HapticFeedback.lightImpact();
      if (!mounted) return;
      // The coins went and the message that says so didn't: said as it is, so nobody sends them a second time.
      toast(context, written ? 'Sent ${card.amount} to ${widget.name}' : '${card.amount} went to ${widget.name}, but the card couldn\'t be put in the chat. Tell them yourself.');
      Navigator.of(context).pop();
    } on WalletError catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _problem = e.message;
        _unsure = e.unsure;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _problem = 'That didn\'t work. Look in your wallet before sending again.';
        _unsure = true;
      });
    }
  }

  Future<void> _askForAddress() async {
    if (_asking) return;
    setState(() => _asking = true);
    var sent = false;
    try {
      sent = await widget.write(const WalletAsk().words);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _asking = false);
    toast(context, sent ? 'Asked ${widget.name} for a wallet address' : 'Couldn\'t ask ${widget.name}. Check your connection and try again.');
    if (sent) Navigator.of(context).pop();
  }

  List<Widget> _noWallet(Tokens t) => [
        PaneSection(title: 'First, a wallet', description: Text('Coins are sent from a wallet of your own. Uplink holds none.'.t), children: [
          SettingRow(
            key: const ValueKey('send-coins-connect'),
            icon: AppIcon(LucideMore.circleDollarSign, size: 18),
            label: 'Connect a wallet',
            hint: Text(wallet.setUp ? 'MetaMask, Rainbow, Trust Wallet and others, over WalletConnect.'.t : 'Not available in this build of Uplink.'.t),
            onPress: () => push<void>(context, (_) => WalletScreen(wallet: widget.wallet)),
          ),
        ]),
      ];

  List<Widget> _noAddress(Tokens t) => [
        PaneSection(
          title: 'Where to send',
          description: Text('${widget.name} hasn\'t shared a wallet address with you here. An address is only ever taken from ${widget.name}, in this chat, never typed or looked up.'),
          children: [
            SettingRow(
              key: const ValueKey('send-coins-ask'),
              icon: AppIcon(LucideMore.messageCircle, size: 18),
              label: _asking ? 'Asking…' : 'Ask ${widget.name} for it',
              hint: Text('A message in the chat. ${widget.name} answers it with a press, and then you can send.'),
              disabled: _asking,
              onPress: _asking ? null : () => unawaited(_askForAddress()),
            ),
          ],
        ),
      ];

  List<Widget> _form(Tokens t, WalletAddress theirs) {
    final gap = SizedBox(height: t.space(5));
    final chains = _chains;
    final chain = _chain;
    final v = _value;
    final why = _why;
    if (chain != null) _readBalance(chain);
    final holds = chain == null ? null : _holds[chain.id];
    final walletName = wallet.session?.peer.name ?? 'your wallet';
    return [
      PaneSection(title: 'To', children: [
        SettingRow(
          key: const ValueKey('send-coins-to'),
          icon: AppIcon(Lucide.circleUser, size: 18),
          label: widget.name,
          hint: Text(theirs.address, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), mono: true)),
        ),
      ]),
      gap,
      if (chains.isEmpty)
        PaneSection(title: 'On', children: [
          SettingRow(
            key: const ValueKey('send-coins-no-chain'),
            icon: AppIcon(Lucide.circleAlert, size: 18),
            label: 'No chain in common',
            hint: Text('${widget.name}\'s address is for ${theirs.chainWords}, and $walletName shared no account there. Connect your wallet again with that network switched on.'),
          ),
        ])
      else ...[
        PaneSection(title: 'On', children: [
          for (final c in chains)
            SettingRow(
              key: ValueKey('send-coins-chain-${c.id}'),
              label: c.name,
              hint: Text('Sends ${c.symbol}'),
              control: Pick(checked: c == chain, label: 'Send on ${c.name}', disabled: _sending, onPress: () => setState(() => _chosen = c)),
            ),
        ]),
        gap,
        PaneSection(
          title: 'How much',
          footer: Text(holds == null ? 'Your wallet adds the network\'s fee.'.t : 'Your wallet holds about ${coinsAbout(holds)} ${chain!.symbol} on ${chain.name}, and adds the network\'s fee.', key: const ValueKey('send-coins-holds')),
          children: [
            SettingRowBox(
              child: GlacierInput(
                key: const ValueKey('send-coins-amount'),
                controller: _amount,
                placeholder: '0.05',
                ariaLabel: 'How much ${chain!.symbol}',
                autoFocus: true,
                inputMode: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
                maxLength: 40,
                disabled: _sending,
              ),
            ),
          ],
        ),
        gap,
        PaneSection(title: 'A note, if you like', children: [
          SettingRowBox(
            child: GlacierInput(
              key: const ValueKey('send-coins-note'),
              controller: _note,
              placeholder: 'For the pizza'.t,
              ariaLabel: 'A note',
              autoCapitalize: TextCapitalization.sentences,
              maxLength: walletNoteMost,
              disabled: _sending,
            ),
          ),
        ]),
        gap,
        PaneSection(children: [
          SettingRow(
            key: const ValueKey('send-coins-send'),
            icon: AppIcon(Lucide.send, size: 18),
            label: _sending ? 'Waiting for $walletName…' : (why == null && v != null ? 'Send ${coinsOf(v, chain)} to ${widget.name}' : 'Send'),
            hint: Text(
              _sending ? (wallet.onPhone ? 'Approve it in $walletName, then come back here.' : 'Approve it in $walletName on your phone.') : (_problem ?? why ?? 'Your wallet shows the transfer and asks you to approve it. A card in the chat tells ${widget.name}.'),
              key: const ValueKey('send-coins-hint'),
              style: _unsure && !_sending ? pageText(t, t.fontSize('sm'), color: t.color('app-ink'), weight: 'semibold', height: 1.4) : null,
            ),
            disabled: why != null || _sending,
            onPress: why == null && !_sending ? _ask : null,
          ),
          if (_sending && wallet.walletLink != null)
            SettingRow(key: const ValueKey('send-coins-open'), icon: AppIcon(Lucide.externalLink, size: 18), label: 'Open $walletName', onPress: () => unawaited(wallet.openWallet())),
          if (_sending)
            SettingRow(
              key: const ValueKey('send-coins-stop'),
              icon: AppIcon(Lucide.x, size: 18),
              label: 'Stop waiting',
              hint: Text('The request stays in your wallet for five minutes. Approved there, it still sends, and its card is still put in the chat.'.t),
              onPress: wallet.stopWaiting,
            ),
        ]),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theirs = _theirs;
    return GhostPage(
      title: 'Send coins',
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: LayoutBuilder(builder: (context, box) {
          final side = math.max(t.space(4), (box.maxWidth - 640) / 2);
          return ListView(padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(8) + MediaQuery.paddingOf(context).bottom), children: [
            if (!wallet.loaded) const SizedBox.shrink() else if (wallet.session == null) ..._noWallet(t) else if (theirs == null) ..._noAddress(t) else ..._form(t, theirs),
          ]);
        }),
      ),
    );
  }
}
