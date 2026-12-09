/// Paid circles on the screen (lib/circles/paid_circle.dart; Matt, 2026-12-09): Circle settings › Paid, where the owner
/// or an admin sets what the circle costs and who reads it free, and the card a member sees in a paid circle's space
/// until they have paid, or where their balance for posts has run out.
///
/// Every payment goes from the built-in wallet through its approval sheet (lib/ui/wallet/own_approve.dart): letting the
/// circle's pass take the price, then paying. None of it is offered on an iPhone or iPad (Matt: "skip iOS features for
/// now"): the App Store has content bought in an app paid through Apple. A member who paid elsewhere reads there as
/// anywhere.
library;

import 'dart:async';

import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../circles/circles.dart';
import '../../circles/paid_circle.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../platform_info.dart';
import '../../wallet/chains.dart';
import '../../wallet/wallet.dart';
import '../wallet/own_approve.dart';
import '../computers.dart' show PairButton;
import 'new_circle.dart' show circlePeople;

/// Whether paid circles are offered on this device: not on iOS, and only once the CirclePass is on the chain.
bool get paidCirclesHere => !PlatformInfo.isIOS && OwnChain.circlePass != null && WalletAsset.stardust != null;

/// Stardust written for a person: "10", "0.25".
String stardustWords(BigInt units) => coinsWords(units, places: 18);

/// What [pay] costs, in a line: "10 Stardust, for life", "10 Stardust every 30 days", and what a post costs.
String payWords(CirclePay pay) {
  final parts = [
    if (pay.sellsAccess)
      pay.forever
          ? '{n} Stardust, for life'.tf({'n': stardustWords(pay.price)})
          : (pay.periodDays == 1 ? '{n} Stardust a day'.tf({'n': stardustWords(pay.price)}) : '{n} Stardust every {days} days'.tf({'n': stardustWords(pay.price), 'days': '${pay.periodDays}'})),
    if (pay.billsPosts) '{n} Stardust a post'.tf({'n': stardustWords(pay.postPrice)}),
  ];
  return parts.join(' · ');
}

/// How access is sold, as the section chooses it.
enum _Access { none, once, period }

/// Circle settings › Paid.
class CirclePaidSection extends StatefulWidget {
  const CirclePaidSection({super.key, required this.circle});
  final Circle circle;

  @override
  State<CirclePaidSection> createState() => _CirclePaidSectionState();
}

class _CirclePaidSectionState extends State<CirclePaidSection> {
  late final CirclePay? _was = widget.circle.manifest.pay;
  late _Access _access = _was == null || !_was.sellsAccess ? _Access.none : (_was.forever ? _Access.once : _Access.period);
  late final _price = TextEditingController(text: _was != null && _was.sellsAccess ? stardustWords(_was.price) : '');
  late final _days = TextEditingController(text: _was != null && _was.sellsAccess && !_was.forever ? '${_was.periodDays}' : '30');
  late final _post = TextEditingController(text: _was != null && _was.billsPosts ? stardustWords(_was.postPrice) : '');
  bool _busy = false;
  String? _said;

  @override
  void dispose() {
    _price.dispose();
    _days.dispose();
    _post.dispose();
    super.dispose();
  }

  /// The terms the fields say, for this owner's wallet; null with a reason in [_said] where they don't add up.
  CirclePay? _terms(String wallet) {
    final price = _access == _Access.none ? BigInt.zero : parseCoins(_price.text.trim(), places: 18);
    final days = _access == _Access.period ? int.tryParse(_days.text.trim()) : 0;
    final post = _post.text.trim().isEmpty ? BigInt.zero : parseCoins(_post.text.trim(), places: 18);
    if (price == null || (_access != _Access.none && price <= BigInt.zero)) {
      _said = 'Say a price in Stardust.'.t;
      return null;
    }
    if (days == null || (_access == _Access.period && (days < 1 || days > 3650))) {
      _said = 'Say how many days a payment buys, 1 to 3650.'.t;
      return null;
    }
    if (post == null) {
      _said = 'Say what a post costs, or leave it empty.'.t;
      return null;
    }
    if (price == BigInt.zero && post == BigInt.zero) {
      _said = 'Choose a price for access or for posts, or make it free.'.t;
      return null;
    }
    final was = _was;
    return CirclePay(
      owner: wallet,
      // The same tag where the same wallet set it before: time bought stays bought.
      tag: was != null && was.owner.toLowerCase() == wallet.toLowerCase() ? was.tag : CirclePay.newTag(),
      chain: OwnChain.chain.id,
      contract: OwnChain.circlePass!,
      price: price,
      periodDays: days,
      postPrice: post,
    );
  }

  Future<void> _save({bool free = false}) async {
    final wallet = Wallet.instance;
    final own = wallet.own;
    if (own == null || _busy) return;
    final c = Circles.instance.bySeed(widget.circle.seed) ?? widget.circle;
    final pay = free ? c.manifest.pay : _terms(own.address);
    if (pay == null) {
      setState(() {});
      return;
    }
    setState(() {
      _busy = true;
      _said = null;
    });
    try {
      // On the chain first, from the owner's wallet: payments go by what it says there. Free again: its terms taken
      // away there (no payee), so nothing more can be paid.
      await wallet.callOwn(
        asset: WalletAsset.stardust!,
        contract: pay.contract,
        data: PassCalls.setTermsCall(pay, free ? '0x0000000000000000000000000000000000000000' : own.address),
        to: pay.contract,
        value: BigInt.zero,
        call: 'terms',
        approve: (q) => approveOwnSend(context, q, name: c.name),
      );
      final ok = await Circles.instance.setPay(c, free ? null : pay);
      if (mounted) setState(() => _said = ok ? (free ? 'It is free again.'.t : 'Saved. Members who haven\'t paid stop getting new messages.'.t) : 'Couldn\'t change the circle'.t);
    } on WalletError catch (e) {
      if (mounted) setState(() => _said = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _nameOf(Circle c, String id) => circlePeople(c).where((p) => p.id == id).firstOrNull?.name ?? '${id.substring(0, 8)}…';

  /// Brings [r], [id]'s newest receipt, to the CirclePass: its payee (this wallet) is paid what it adds.
  Future<void> _collect(CirclePay pay, String id, SpendReceipt r) async {
    final wallet = Wallet.instance;
    if (wallet.own == null || _busy) return;
    setState(() {
      _busy = true;
      _said = null;
    });
    try {
      await wallet.callOwn(
        asset: WalletAsset.stardust!,
        contract: pay.contract,
        data: PassCalls.collectCall(pay, id, r),
        to: pay.contract,
        value: BigInt.zero,
        call: 'collect',
        approve: (q) => approveOwnSend(context, q, name: widget.circle.name),
      );
      PaidPosts.instance.collected(pay, id, r.wallet);
      if (mounted) setState(() => _said = 'Collected. It reaches your wallet in a few seconds.'.t);
    } on WalletError catch (e) {
      if (mounted) setState(() => _said = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = Circles.instance.bySeed(widget.circle.seed) ?? widget.circle;
    final gap = SizedBox(height: t.space(6));
    // The owner alone: they name where payments go, and sign the terms (review M-3).
    final edit = Circles.instance.signer?.id == c.manifest.ownerId;
    final pay = c.manifest.pay;
    final collect = pay == null || !pay.billsPosts ? const <({String id, SpendReceipt r})>[] : PaidPosts.instance.toCollect(pay);
    if (!paidCirclesHere) {
      return SettingsCallout(child: Text(PlatformInfo.isIOS ? 'Make a circle paid from Uplink on Android or a computer.'.t : 'Paid circles open once their contract is on {network}.'.tf({'network': OwnChain.chain.name})));
    }
    if (Wallet.instance.own == null) return SettingsCallout(child: const Tr('Payments go to your Uplink wallet. Make one in Settings › Wallet first.'));
    Widget field(TextEditingController ctl, String key, String placeholder, {bool whole = false}) => SettingRowBox(
          child: GlacierInput(
            key: ValueKey(key),
            controller: ctl,
            placeholder: placeholder,
            ariaLabel: placeholder,
            inputMode: TextInputType.numberWithOptions(decimal: !whole),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(whole ? r'[0-9]' : r'[0-9.]'))],
            maxLength: 12,
            disabled: _busy || !edit,
          ),
        );
    final people = [for (final p in circlePeople(c)) if (!p.owner && !p.admin) p];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (pay != null) ...[SettingsCallout(child: Text('Now: {terms}'.tf({'terms': payWords(pay)}))), SizedBox(height: t.space(4))],
      PaneSection(
        title: 'Reading',
        description: const Tr('Only members who paid, and those you let in free, get new messages. The owner and admins always do. Members whose time runs out keep what they already read.'),
        children: [
          for (final (a, label, hint) in [
            (_Access.none, 'Free to read'.t, null),
            (_Access.once, 'Pay once, for life'.t, null),
            (_Access.period, 'Pay for a number of days'.t, 'Paying again adds on from when it would run out'.t),
          ])
            SettingRow(
              key: ValueKey('circle-paid-${a.name}'),
              icon: AppIcon(_access == a ? Lucide.check : Lucide.circle, size: 18),
              label: label,
              hint: hint == null ? null : Text(hint),
              onPress: _busy || !edit ? null : () => setState(() => _access = a),
            ),
          if (_access != _Access.none) field(_price, 'circle-paid-price', 'Price in Stardust'.t),
          if (_access == _Access.period) field(_days, 'circle-paid-days', 'Days a payment buys'.t, whole: true),
        ],
      ),
      gap,
      PaneSection(
        title: 'Posting',
        description: const Tr('Members put Stardust aside and each post they make takes this much of it. Announcement spaces, where only admins post, are never billed. Leave it empty for posts to cost nothing.'),
        children: [field(_post, 'circle-paid-post', 'Stardust a post'.t)],
      ),
      gap,
      PaneSection(
        description: const Tr('Payments go to your Uplink wallet. Uplink keeps 5% of each one.'),
        children: [
          SettingRow(
            key: const ValueKey('circle-paid-save'),
            icon: AppIcon(Lucide.ticket, size: 18),
            label: _busy ? 'Working…'.t : 'Save prices'.t,
            hint: _said == null ? null : Text(_said!, key: const ValueKey('circle-paid-said')),
            disabled: _busy || !edit,
            onPress: _busy || !edit ? null : () => unawaited(_save()),
          ),
          if (pay != null)
            SettingRow(
              key: const ValueKey('circle-paid-free'),
              icon: AppIcon(Lucide.x, size: 18),
              label: 'Make it free again',
              disabled: _busy || !edit,
              onPress: _busy || !edit ? null : () => unawaited(_save(free: true)),
            ),
        ],
      ),
      if (!edit) ...[gap, SettingsCallout(child: const Tr('Only the circle\'s owner sets its prices.'))],
      if (pay != null && pay.billsPosts && edit) ...[
        gap,
        PaneSection(
          title: 'Collect for posts',
          description: const Tr('Each member\'s newest receipt, as their posts came here. Collect before they leave: a week after they ask for the rest back, it is theirs again.'),
          children: [
            if (collect.isEmpty) const SettingRowBox(child: Tr('Nothing to collect yet.')),
            for (final x in collect)
              SettingRow(
                key: ValueKey('circle-paid-collect-${x.id}-${x.r.wallet}'),
                icon: AppIcon(Lucide.arrowDownToLine, size: 18),
                label: _nameOf(c, x.id),
                hint: Text('Up to {n} Stardust in all'.tf({'n': stardustWords(x.r.total)})),
                disabled: _busy,
                onPress: _busy ? null : () => unawaited(_collect(pay, x.id, x.r)),
              ),
          ],
        ),
      ],
      if (pay != null && pay.sellsAccess) ...[
        gap,
        PaneSection(
          title: 'Let in free',
          description: const Tr('These members read without paying.'),
          children: [
            if (people.isEmpty) const SettingRowBox(child: Tr('No members yet.')),
            for (final p in people)
              SettingRow(
                key: ValueKey('circle-paid-comp-${p.id}'),
                icon: AppIcon(c.manifest.comped.contains(p.id) ? Lucide.check : Lucide.circle, size: 18),
                label: p.name,
                disabled: !edit,
                onPress: !edit ? null : () => unawaited(Circles.instance.setComped(c, p.id, off: c.manifest.comped.contains(p.id))),
              ),
          ],
        ),
      ],
    ]);
  }
}

/// What a member sees in a paid circle's space: the price and a way to pay, where they may not read it yet ([reading]
/// false), or a way to put Stardust aside for posts, where their balance has run out. Nothing where neither.
class PaidCircleCard extends StatefulWidget {
  const PaidCircleCard({super.key, required this.circle, required this.reading});
  final Circle circle;

  /// Whether this device may read the circle already: it then offers only the balance for posts.
  final bool reading;

  @override
  State<PaidCircleCard> createState() => _PaidCircleCardState();
}

class _PaidCircleCardState extends State<PaidCircleCard> {
  bool _busy = false;
  String? _said;

  /// Lets the pass take [cost] where it may not already, then runs [call] (the payment) for [cost].
  Future<void> _pay(CirclePay pay, BigInt cost, String data) async {
    final wallet = Wallet.instance, own = wallet.own;
    if (own == null || _busy) return;
    setState(() {
      _busy = true;
      _said = null;
    });
    final name = widget.circle.name;
    try {
      final asset = WalletAsset.stardust!;
      await wallet.callOwn(
        asset: asset,
        contract: OwnChain.stardustToken!,
        data: PassCalls.approveCall(pay.contract, cost),
        to: pay.contract,
        value: cost,
        call: 'allow',
        approve: (q) => approveOwnSend(context, q, name: name),
      );
      if (!mounted) return;
      await wallet.callOwn(asset: asset, contract: pay.contract, data: data, to: pay.contract, value: cost, call: 'pay', approve: (q) => approveOwnSend(context, q, name: name));
      if (mounted) setState(() => _said = 'Paid. The circle opens once the network has it, in a few seconds.'.t);
      final me = Circles.instance.signer?.id;
      if (me == null) return;
      // Read again until the chain has it, then the circle's key asked for at once.
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        final until = await PaidAccess.instance.until(pay, me, fresh: true).catchError((_) => 0);
        final account = pay.billsPosts ? await PaidAccess.instance.account(pay, me, own.address, fresh: true).catchError((_) => PassAccount.none) : null;
        if (until == -1 || until * 1000 > DateTime.now().millisecondsSinceEpoch || (account?.deposited ?? BigInt.zero) > BigInt.zero) break;
      }
      Circles.instance.askKeyAgain(widget.circle);
    } on WalletError catch (e) {
      if (mounted) setState(() => _said = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pay = widget.circle.manifest.pay;
    final me = Circles.instance.signer?.id;
    if (pay == null || me == null) return const SizedBox.shrink();
    final buy = !widget.reading && pay.sellsAccess;
    final words = payWords(pay);
    final style = pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'));
    final choices = <Widget>[];
    if (!paidCirclesHere) {
      choices.add(Text(PlatformInfo.isIOS ? 'Pay for this circle from Uplink on Android or a computer.'.t : 'Paying isn\'t open on this network yet.'.t, style: style));
    } else if (Wallet.instance.own == null) {
      choices.add(Text('Make an Uplink wallet in Settings › Wallet to pay.'.t, style: style));
    } else if (buy) {
      final periods = pay.forever ? const [1] : const [1, 3, 12];
      for (final n in periods) {
        final cost = pay.price * BigInt.from(n);
        choices.add(PairButton(
          key: ValueKey('paid-buy-$n'),
          icon: Lucide.ticket,
          onPressed: _busy ? null : () => unawaited(_pay(pay, cost, PassCalls.buyCall(pay, me, n, cost))),
          label: pay.forever ? 'Pay {n} Stardust'.tf({'n': stardustWords(cost)}) : '{days} days for {n} Stardust'.tf({'days': '${pay.periodDays * n}', 'n': stardustWords(cost)}),
        ));
      }
    } else {
      for (final n in const [10, 50, 200]) {
        final cost = pay.postPrice * BigInt.from(n);
        choices.add(PairButton(
          key: ValueKey('paid-deposit-$n'),
          icon: Lucide.ticket,
          onPressed: _busy ? null : () => unawaited(_pay(pay, cost, PassCalls.depositCall(pay, me, cost))),
          label: '{posts} posts for {n} Stardust'.tf({'posts': '$n', 'n': stardustWords(cost)}),
        ));
      }
    }
    return Padding(
      key: const ValueKey('paid-circle-card'),
      padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(3), t.space(4), t.space(2)),
      child: SettingsCallout(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(buy ? '{name} is paid: {terms}'.tf({'name': widget.circle.name, 'terms': words}) : 'Posting here costs {n} Stardust a post, and your balance for posts has run out.'.tf({'n': stardustWords(pay.postPrice)}),
              style: pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink'))),
          SizedBox(height: t.space(2)),
          Wrap(spacing: t.space(2), runSpacing: t.space(2), children: choices),
          if (_said != null) ...[SizedBox(height: t.space(2)), Text(_said!, key: const ValueKey('paid-circle-said'), style: style)],
        ]),
      ),
    );
  }
}

/// The Stardust this wallet has put aside for posts in paid circles, on the Uplink wallet's page, and the way to take
/// back what is left: ask (`leave`, which stops posting there at once), wait the week's notice, then take it
/// (`withdraw`). Nothing where there is none.
class PostBalancesSection extends StatefulWidget {
  const PostBalancesSection({super.key});

  @override
  State<PostBalancesSection> createState() => _PostBalancesSectionState();
}

class _PostBalancesSectionState extends State<PostBalancesSection> {
  bool _busy = false;
  String? _said;

  @override
  void initState() {
    super.initState();
    PaidAccess.instance.addListener(_changed);
    Circles.instance.addListener(_changed);
  }

  @override
  void dispose() {
    PaidAccess.instance.removeListener(_changed);
    Circles.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _run(Circle c, CirclePay pay, String data, String call, String done) async {
    final wallet = Wallet.instance, own = wallet.own, me = Circles.instance.signer?.id;
    if (own == null || me == null || _busy) return;
    setState(() {
      _busy = true;
      _said = null;
    });
    try {
      await wallet.callOwn(asset: WalletAsset.stardust!, contract: pay.contract, data: data, to: pay.contract, value: BigInt.zero, call: call, approve: (q) => approveOwnSend(context, q, name: c.name));
      if (mounted) setState(() => _said = done);
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        final was = PaidAccess.instance.heldAccount(pay, me, own.address);
        final now = await PaidAccess.instance.account(pay, me, own.address, fresh: true).catchError((_) => PassAccount.none);
        if (was == null || was.leavingAt != now.leavingAt || was.epoch != now.epoch) break;
      }
    } on WalletError catch (e) {
      if (mounted) setState(() => _said = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final own = Wallet.instance.own, me = Circles.instance.signer?.id;
    if (!paidCirclesHere || own == null || me == null) return const SizedBox.shrink();
    final now = PaidAccess.instance.clock() ~/ 1000;
    final rows = <Widget>[];
    for (final c in Circles.instance.all) {
      final pay = c.manifest.pay;
      if (pay == null || !pay.billsPosts) continue;
      final a = PaidAccess.instance.heldAccount(pay, me, own.address);
      final b = a == null ? null : takeBackOf(a, now);
      if (b == null) continue;
      final rest = b.rest;
      final key = 'wallet-post-balance-${c.seed.substring(0, 8)}';
      if (b.open) {
        final left = PaidPosts.instance.left(pay, me, own.address) ?? rest;
        rows.add(SettingRow(
          key: ValueKey(key),
          icon: AppIcon(Lucide.ticket, size: 18),
          label: c.name,
          hint: Text('{n} Stardust left for posts'.tf({'n': stardustWords(left)})),
          value: const Tr('Take back'),
          disabled: _busy,
          onPress: _busy ? null : () => unawaited(_run(c, pay, PassCalls.leaveCall(pay, me), 'leave', 'Asked. The rest is yours to take back in a week.'.t)),
        ));
      } else if (b.waiting) {
        final days = b.days;
        rows.add(SettingRow(
          key: ValueKey(key),
          icon: AppIcon(Lucide.clock, size: 18),
          label: c.name,
          hint: Text(days == 1
              ? 'Up to {n} Stardust comes back tomorrow. Putting more aside there calls it off.'.tf({'n': stardustWords(rest)})
              : 'Up to {n} Stardust comes back in {days} days. Putting more aside there calls it off.'.tf({'n': stardustWords(rest), 'days': '$days'})),
        ));
      } else {
        rows.add(SettingRow(
          key: ValueKey(key),
          icon: AppIcon(Lucide.arrowDownToLine, size: 18),
          label: c.name,
          hint: Text('{n} Stardust is ready to come back'.tf({'n': stardustWords(rest)})),
          value: const Tr('Take it'),
          disabled: _busy,
          onPress: _busy ? null : () => unawaited(_run(c, pay, PassCalls.withdrawCall(pay, me), 'takeback', 'Taken back. It reaches your wallet in a few seconds.'.t)),
        ));
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: context.tokens.space(5)),
      child: PaneSection(
        key: const ValueKey('wallet-post-balances'),
        title: 'Put aside for posts',
        description: const Tr('Stardust you put aside in paid circles, for the posts you make there. Taking it back stops your posting there; the owner has a week to collect for posts already made.'),
        footer: _said == null ? null : Text(_said!, key: const ValueKey('wallet-post-balances-said')),
        children: rows,
      ),
    );
  }
}
