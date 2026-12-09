/// Moving Stardust between Uplink and the built-in wallet (Matt, 2026-12-08: "merge the deposit withdraw flow work as
/// well"). Stardust is the app's first (docs/stardust_token.md): it crosses to the chain only when it is withdrawn, as
/// a voucher the relay signs and the wallet claims on the bridge, and comes back when the wallet sends tokens to the
/// app with a one-time code. Both ends are here: the relay's (lib/stardust/stardust_bridge_api.dart) and the wallet's,
/// whose every transaction is shown on the approval sheet first (lib/ui/wallet/own_approve.dart).
///
/// Withdrawing asks the most of the person: the wallet linked a week before, an account and a phone number a month
/// old. The page says which is missing, in the relay's words, rather than hiding the way.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../art/lucide_more.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../me/me.dart' show Me;
import '../../stardust/stardust_bridge_api.dart';
import '../../stardust/stardust_chain.dart';
import '../../stardust/stardust_voucher.dart';
import '../../wallet/chains.dart';
import '../../wallet/wallet.dart';
import '../common.dart';
import '../network.dart' show dayWords;
import '../souls.dart' show stardustGold;
import 'own_approve.dart';
import 'stardust_links.dart';

/// The page: [deposit] for tokens into the app, otherwise withdrawing Stardust to the wallet.
class StardustMoveScreen extends StatefulWidget {
  const StardustMoveScreen({super.key, required this.deposit, this.wallet, this.api, this.open});
  final bool deposit;

  /// Opens a page of the chain's explorer; the browser unless a test says.
  final OpenUrl? open;

  /// For a test; the app's own otherwise.
  final Wallet? wallet;
  final StardustBridgeApi? api;

  @override
  State<StardustMoveScreen> createState() => _StardustMoveScreenState();
}

class _StardustMoveScreenState extends State<StardustMoveScreen> {
  late final Wallet wallet = widget.wallet ?? Wallet.instance;
  late final StardustBridgeApi api = widget.api ?? StardustBridgeApi.live();
  final _amount = TextEditingController();

  StardustStanding? _standing;
  BigInt? _tokens;
  String? _problem;
  String? _done;

  /// The last transaction sent from here (a claim or a deposit), for its page on the explorer.
  String? _tx;
  bool _busy = false;
  bool _read = false;

  String get _address => wallet.own!.address;
  WalletAsset get _asset => WalletAsset.stardust!;
  StardustChain get _chain => StardustChain.monadTestnet;

  @override
  void initState() {
    super.initState();
    // What was said of the last thing done goes once another amount is typed.
    _amount.addListener(() => setState(() => _done = _problem = null));
    unawaited(_readAll());
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _readAll() async {
    StardustStanding? s;
    String? problem;
    try {
      s = await api.standing();
    } on StardustMoveError catch (e) {
      problem = e.message;
    }
    final tokens = await wallet.balance(_asset.chain, asset: _asset);
    if (!mounted) return;
    setState(() {
      _standing = s;
      _tokens = tokens;
      _problem = problem;
      _read = true;
    });
  }

  bool get _linked => _standing?.wallet != null && _standing!.wallet == _address.toLowerCase();

  int? get _n {
    final n = int.tryParse(_amount.text.trim());
    return n == null || n <= 0 ? null : n;
  }

  Future<void> _run(Future<String?> Function() job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
      _done = null;
    });
    try {
      final done = await job();
      if (mounted) setState(() => _done = done);
    } on StardustMoveError catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } on WalletError catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _readAll();
  }

  Future<void> _link() => _run(() async {
    final ready = await api.link(_address, wallet.own!.signText);
    return DateTime.fromMillisecondsSinceEpoch(ready).isAfter(DateTime.now()) ? 'Linked. Stardust can be withdrawn to it from {date}.'.tf({'date': dayWords(ready)}) : 'Linked.'.t;
  });

  Future<String?> _claim(StardustVoucher v) async {
    final bridge = _chain.bridge!;
    final hash = await wallet.callOwn(asset: _asset, contract: bridge, data: v.claimCall(), to: _address, value: v.amount, call: 'withdraw', approve: (q) => approveOwnSend(context, q));
    if (mounted) setState(() => _tx = hash);
    return 'Claimed. It reaches your wallet in a few seconds ({hash}).'.tf({'hash': '${hash.substring(0, 10)}…'});
  }

  Future<void> _withdraw() => _run(() async {
    final n = _n!;
    final v = await api.withdraw(n, to: _address);
    if (!mounted) return null;
    return _claim(v);
  });

  Future<void> _deposit() => _run(() async {
    final n = _n!;
    final units = StardustUnits.of(n);
    final code = await api.code();
    if (!mounted) return null;
    final hash = await wallet.callOwn(
      asset: _asset,
      contract: _chain.token!,
      data: StardustCalls.sendToAppCall(code.code, units),
      to: 'Uplink',
      value: units,
      call: 'deposit',
      approve: (q) => approveOwnSend(context, q),
    );
    if (mounted) setState(() => _tx = hash);
    return 'Sent. Your Stardust in Uplink goes up once Monad has made it final, in a minute or so.'.t;
  });

  String? _why() {
    final n = _n;
    if (n == null) return 'Say how many, in whole Stardust.'.t;
    if (widget.deposit) {
      final held = _tokens == null ? null : StardustUnits.wholeOf(_tokens! - _tokens!.remainder(StardustUnits.one));
      if (held != null && BigInt.from(n) > held) return 'Your wallet holds {n} Stardust.'.tf({'n': '$held'});
      return null;
    }
    if (!_linked) return 'Link your Uplink wallet first.'.t;
    final free = _standing?.free;
    if (free != null && n > free) return '{n} of your Stardust can be withdrawn now.'.tf({'n': '$free'});
    return null;
  }

  List<Widget> _body(Tokens t) {
    final gap = SizedBox(height: t.space(5));
    final deposit = widget.deposit;
    final style = pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink-2'));
    final s = _standing;
    final open = s?.open(DateTime.now()) ?? const [];
    final why = _why();
    final n = _n;
    return [
      PaneSection(
        title: deposit ? 'Deposit Stardust into Uplink' : 'Withdraw Stardust to your wallet',
        description: Text(
          deposit
              ? 'Stardust in your Uplink wallet goes back into the app, where it can be spent. The tokens are burned on {network}, and your Stardust here goes up by as many.'.tf({
                  'network': _chain.name,
                })
              : 'Stardust leaves the app as tokens in your Uplink wallet, on {network}. You approve a claim, which costs a little MON.'.tf({'network': _chain.name}),
        ),
        children: [
          SettingRow(
            key: const ValueKey('stardust-move-in-app'),
            icon: AppIcon(Lucide.sparkles, size: 18, color: stardustGold(t)),
            label: 'Free to withdraw',
            hint: const Tr('Gifts stay in the app, and earnings wait 30 days.'),
            value: Text(s == null ? (_read ? '—' : '…') : '${s.free}', style: style),
          ),
          SettingRow(
            key: const ValueKey('stardust-move-in-wallet'),
            icon: AppIcon(LucideMore.wallet, size: 18),
            label: 'In your Uplink wallet',
            value: Text(_tokens == null ? (_read ? '—' : '…') : StardustUnits.words(_tokens!), style: style),
          ),
        ],
      ),
      if (!deposit && s != null && !_linked) ...[
        gap,
        PaneSection(
          children: [
            SettingRow(
              key: const ValueKey('stardust-move-link'),
              icon: AppIcon(Lucide.link, size: 18),
              label: 'Link your Uplink wallet',
              hint: Text(
                s.wallet == null
                    ? 'Stardust is only withdrawn to the wallet linked to your account. A wallet can be withdrawn to a week after it is linked.'.t
                    : 'Another wallet is linked now. Linking this one starts the week again.'.t,
              ),
              disabled: _busy,
              onPress: _busy ? null : _link,
            ),
          ],
        ),
      ],
      if (!deposit && open.isNotEmpty) ...[
        gap,
        PaneSection(
          title: 'Waiting to be claimed',
          children: [
            for (final v in open)
              SettingRow(
                key: ValueKey('stardust-move-claim-${v.voucher.id}'),
                icon: AppIcon(Lucide.arrowDownToLine, size: 18),
                label: 'Claim {n} Stardust'.tf({'n': '${v.n}'}),
                hint: Text('Not claimed by {date}, it comes back to the app.'.tf({'date': dayWords(v.voucher.deadline * 1000)})),
                disabled: _busy,
                onPress: _busy ? null : () => unawaited(_run(() async => _claim(await api.checked(v.voucher, to: _address)))),
              ),
          ],
        ),
      ],
      gap,
      PaneSection(
        title: 'How much Stardust',
        children: [
          SettingRowBox(
            child: GlacierInput(
              key: const ValueKey('stardust-move-amount'),
              controller: _amount,
              placeholder: '1000',
              ariaLabel: 'How much Stardust',
              inputMode: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 9,
              disabled: _busy,
            ),
          ),
        ],
      ),
      gap,
      PaneSection(
        children: [
          SettingRow(
            key: const ValueKey('stardust-move-go'),
            icon: AppIcon(deposit ? Lucide.arrowUpToLine : Lucide.arrowDownToLine, size: 18),
            label: _busy ? 'Working…'.t : (deposit ? (n == null ? 'Deposit'.t : 'Deposit {n} Stardust'.tf({'n': '$n'})) : (n == null ? 'Withdraw'.t : 'Withdraw {n} Stardust'.tf({'n': '$n'}))),
            hint: Text(_problem ?? _done ?? why ?? 'You see the network\'s fee and approve it before anything is sent.'.t, key: const ValueKey('stardust-move-hint')),
            disabled: why != null || _busy,
            onPress: why == null && !_busy ? (deposit ? _deposit : _withdraw) : null,
          ),
        ],
      ),
      gap,
      StardustChainLinks(chain: _chain, address: _address, tx: _tx, open: widget.open),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GhostPage(
      title: widget.deposit ? 'Deposit Stardust'.t : 'Withdraw Stardust'.t,
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: LayoutBuilder(
          builder: (context, box) {
            final side = math.max(t.space(4), (box.maxWidth - 640) / 2);
            return ListView(
              padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(8) + MediaQuery.paddingOf(context).bottom),
              children: [
                // Stardust v2: the chain is the only ledger, and Stardust is in the wallet already. Nothing to move.
                if (Me.instance.chain != null)
                  PaneSection(children: [SettingRow(key: const ValueKey('stardust-move-chain-only'), icon: AppIcon(LucideMore.wallet, size: 18), label: 'Your Stardust is in your wallet already.')])
                else if (wallet.own == null || WalletAsset.stardust == null)
                  const SizedBox.shrink()
                else
                  ..._body(t),
              ],
            );
          },
        ),
      ),
    );
  }
}
