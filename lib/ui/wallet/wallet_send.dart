/// Sending coins to a friend from a chat with them (Matt, 2026-11-28: "the ability to send crypto between friends
/// within the app"; on Monad alone since 2026-12-10): the page it is done from. The transfer itself is asked of the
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

import '../../analytics/analytics.dart';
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
import 'coin_icon.dart';
import 'own_approve.dart';
import 'wallet_screen.dart';

class SendCoinsScreen extends StatefulWidget implements UsagePage {
  const SendCoinsScreen({super.key, required this.friend, required this.name, required this.address, required this.write, this.wallet, this.book, this.paying});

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

  /// The friend's request this pays, where it pays one: what, how much and where are its own, and only the note is
  /// left to choose. Its address is the friend's word in the chat, as an address card's is.
  final WalletRequest? paying;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'wallet/send';

  @override
  State<SendCoinsScreen> createState() => _SendCoinsScreenState();
}

class _SendCoinsScreenState extends State<SendCoinsScreen> with WidgetsBindingObserver, WalletAttending<SendCoinsScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  WalletAsset? _chosen;
  bool _sending = false;
  bool _asking = false;

  /// Why the last try didn't go, under Send until something is changed. [_unsure]: the wallet was asked and nothing
  /// was heard, so it is not known whether coins went.
  String? _problem;
  bool _unsure = false;

  /// The request this page last opened the wallet for, so it is opened once a request and not at every redraw.
  int? _openedFor;
  final Map<String, BigInt?> _holds = {};

  @override
  Wallet get wallet => widget.wallet ?? Wallet.instance;
  WalletBook get _book => widget.book ?? WalletBook.instance;

  @override
  void initState() {
    super.initState();
    final paying = widget.paying;
    if (paying != null) {
      _chosen = paying.asset;
      _amount.text = coinsWords(paying.value, places: paying.asset.places);
    }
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

  WalletAddress? get _theirs {
    final paying = widget.paying;
    return paying != null ? WalletAddress.on(paying.asset.chain, paying.to) : _book.of(widget.friend)?.card;
  }

  /// The chains coins can go on: where the friend's address is good and this wallet has an account.
  List<WalletChain> get _chains {
    final theirs = _theirs;
    return theirs == null ? const [] : [for (final c in wallet.chains) if (theirs.goodOn(c)) c];
  }

  /// What can be sent: each chain's own coin and USDC on it, for the chains above.
  List<WalletAsset> get _assets {
    final paying = widget.paying;
    if (paying != null) return _chains.contains(paying.asset.chain) && wallet.assetsOn(paying.asset.chain).contains(paying.asset) ? [paying.asset] : const [];
    return [for (final c in _chains) ...wallet.assetsOn(c)];
  }

  WalletAsset? get _asset {
    final all = _assets;
    return all.contains(_chosen) ? _chosen : all.firstOrNull;
  }

  BigInt? get _value {
    final a = _asset;
    return a == null ? null : parseCoins(_amount.text, places: a.places);
  }

  void _readBalance(WalletAsset asset) {
    if (_holds.containsKey(asset.id)) return;
    _holds[asset.id] = null;
    unawaited(wallet.balance(asset.chain, asset: asset.native ? null : asset).then((b) {
      if (!mounted || b == null) return;
      setState(() => _holds[asset.id] = b);
    }));
  }

  /// Why Send can't be pressed yet, in words under it; null where it can.
  String? get _why {
    final asset = _asset, v = _value;
    if (asset == null) return 'Choose what to send.';
    if (_amount.text.trim().isEmpty) return 'Say how much to send.';
    if (v == null) return asset.places < 18 ? 'That isn\'t an amount. Write it like 25 or 2.50, with at most ${asset.places} decimals.' : 'That isn\'t an amount. Write it like 0.05.';
    if (v <= BigInt.zero) return 'Say how much to send.';
    final holds = _holds[asset.id];
    if (holds != null && v > holds) return 'Your wallet holds about ${coinsAbout(holds, places: asset.places, most: asset.places < 4 ? asset.places : 4)} ${asset.label}.';
    return null;
  }

  void _ask() {
    final asset = _asset, v = _value, theirs = _theirs;
    if (_why != null || asset == null || v == null || theirs == null || _sending) return;
    // The built-in wallet asks on its own sheet, with the fee, once the transfer is worked out (own_approve.dart).
    if (wallet.usingOwn) {
      unawaited(_send(asset, v, theirs.addressOn(asset.chain)!));
      return;
    }
    final other = asset.native ? null : WalletAsset.all.where((a) => a.symbol == asset.symbol && a.chain != asset.chain).firstOrNull;
    // Asked once more, with the amount and its network, the name and the whole address: coins sent are the friend's
    // from then on, and USDC sent on one network does not arrive on the other.
    showChoices(context, title: 'Send ${asset.amount(v)} to ${widget.name}? It goes to ${theirs.addressOn(asset.chain)} on ${asset.chain.name}${other == null ? '' : ', as ${asset.label}, not ${other.label}'}, and can\'t be taken back.', choices: [
      Choice('Send ${asset.amount(v)}', Lucide.send, () => unawaited(_send(asset, v, theirs.addressOn(asset.chain)!))),
    ]);
  }

  Future<void> _send(WalletAsset asset, BigInt value, String to) async {
    final chain = asset.chain;
    if (_sending) return;
    setState(() {
      _sending = true;
      _problem = null;
      _unsure = false;
    });
    final note = WalletPayment.tidyNote(_note.text);
    try {
      final hash = await wallet.send(asset: asset, to: to, value: value, address: widget.address, note: note, request: widget.paying?.id, approve: (q) => approveOwnSend(context, q, name: widget.name));
      final card = WalletPayment(chain: chain, value: value, to: to, tx: hash, note: note, asset: asset, request: widget.paying?.id);
      var written = false;
      try {
        written = await widget.write(card.words);
      } catch (_) {}
      HapticFeedback.lightImpact();
      if (!mounted) return;
      // The coins went and the message that says so didn't: said as it is, so nobody sends them a second time.
      toast(context, written ? 'Sent ${card.label} to ${widget.name}' : '${card.label} went to ${widget.name}, but the card couldn\'t be put in the chat. Tell them yourself.');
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
            hint: Text(wallet.setUp ? 'MetaMask, Phantom, Rainbow, Trust Wallet and others, over WalletConnect.'.t : 'Not available in this build of Uplink.'.t),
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
    final asset = _asset;
    final v = _value;
    final why = _why;
    if (asset != null) _readBalance(asset);
    final holds = asset == null ? null : _holds[asset.id];
    final own = wallet.usingOwn;
    final walletName = own ? 'your Uplink wallet' : wallet.walletName;
    return [
      PaneSection(title: 'To', children: [
        SettingRow(
          key: const ValueKey('send-coins-to'),
          icon: AppIcon(Lucide.circleUser, size: 18),
          label: widget.name,
          hint: Text(theirs.shown, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), mono: true)),
        ),
      ]),
      gap,
      if (chains.isEmpty)
        PaneSection(title: 'On', children: [
          SettingRow(
            key: const ValueKey('send-coins-no-chain'),
            icon: AppIcon(Lucide.circleAlert, size: 18),
            label: 'No chain in common',
            hint: Text(own ? '${widget.name}\'s address is for ${theirs.chainWords}. Your Uplink wallet is on ${OwnChain.chain.name} alone, with MON and Stardust: connect another wallet to send there.' : '${widget.name}\'s address is for ${theirs.chainWords}, and $walletName shared no account there. Connect your wallet again with that network switched on.'),
          ),
        ])
      else ...[
        // What to send, network by network: each asset named with its network and drawn under it, so the one meant is
        // the one chosen.
        for (final c in chains) ...[
          PaneSection(
            title: 'On ${c.name}',
            children: [
              for (final a in WalletAsset.on(c))
                if (_assets.contains(a))
                SettingRow(
                  key: ValueKey('send-coins-asset-${a.id}'),
                  icon: CoinIcon(a, size: 22),
                  label: a.native ? a.symbol : a.label,
                  hint: Text(a.native ? '${c.name}\'s own coin' : _tokenHint(a)),
                  control: Pick(checked: a == asset, label: 'Send ${a.label}', disabled: _sending, onPress: () => setState(() => _chosen = a)),
                ),
            ],
          ),
          SizedBox(height: t.space(3)),
        ],
        SizedBox(height: t.space(2)),
        PaneSection(
          title: 'How much ${asset!.label}',
          footer: Text(
            '${holds == null ? '' : 'Your wallet holds about ${coinsAbout(holds, places: asset.places, most: asset.places < 4 ? asset.places : 4)} ${asset.label}. '}${own ? 'The network\'s fee is paid in MON, and shown before anything is sent.' : asset.native ? 'Your wallet adds the network\'s fee.' : 'Your wallet pays the network\'s fee in ${WalletAsset.nativeOf(asset.chain).symbol}, so it needs a little ${WalletAsset.nativeOf(asset.chain).symbol} too.'}',
            key: const ValueKey('send-coins-holds'),
          ),
          children: [
            SettingRowBox(
              child: GlacierInput(
                key: const ValueKey('send-coins-amount'),
                controller: _amount,
                placeholder: asset.native ? '0.05' : '25',
                ariaLabel: 'How much ${asset.label}',
                autoFocus: true,
                inputMode: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
                maxLength: 40,
                disabled: _sending || widget.paying != null,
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
            label: _sending ? (own ? 'Sending…' : 'Waiting for $walletName…') : (why == null && v != null ? 'Send ${asset.amount(v)} to ${widget.name}' : 'Send'),
            hint: Text(
              _sending
                  ? (own ? 'Working out the fee, then asking you to approve it.' : (wallet.onPhone ? 'Approve it in $walletName, then come back here.' : 'Approve it in $walletName on your phone.'))
                  : (_problem ?? why ?? (own ? 'You see whom it goes to, how much and the fee, and approve it here. A card in the chat tells ${widget.name}.' : 'Your wallet shows the transfer and asks you to approve it. A card in the chat tells ${widget.name}.')),
              key: const ValueKey('send-coins-hint'),
              style: _unsure && !_sending ? pageText(t, t.fontSize('sm'), color: t.color('app-ink'), weight: 'semibold', height: 1.4) : null,
            ),
            disabled: why != null || _sending,
            onPress: why == null && !_sending ? _ask : null,
          ),
          if (_sending && wallet.walletLink != null)
            SettingRow(key: const ValueKey('send-coins-open'), icon: AppIcon(Lucide.externalLink, size: 18), label: 'Open $walletName', onPress: () => unawaited(wallet.openWallet())),
          if (_sending && !own)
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
      title: widget.paying == null ? 'Send coins' : 'Pay ${widget.name}',
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: LayoutBuilder(builder: (context, box) {
          final side = math.max(t.space(4), (box.maxWidth - 640) / 2);
          return ListView(padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(8) + MediaQuery.paddingOf(context).bottom), children: [
            if (!wallet.loaded) const SizedBox.shrink() else if (!wallet.ready) ..._noWallet(t) else if (theirs == null) ..._noAddress(t) else ..._form(t, theirs),
          ]);
        }),
      ),
    );
  }
}

/// The hint under a token to send: what it is and on which network, and, where the same token is offered on another
/// network too, that it is not that one.
String _tokenHint(WalletAsset a) {
  final others = [for (final o in WalletAsset.all) if (o.symbol == a.symbol && o.chain != a.chain) o.label];
  return '${a.name} on ${a.chain.name}.${others.isEmpty ? '' : ' Not the same as ${others.join(', ')}.'}';
}
