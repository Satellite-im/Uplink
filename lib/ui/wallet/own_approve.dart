/// The built-in wallet's approval (lib/wallet/own_wallet.dart): nothing leaves it until the person has seen, on this
/// sheet, to whom it goes, how much, and the network's fee, and pressed to send it. What a wallet app's own approval
/// screen did for a connected wallet.
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/lucide.g.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../wallet/chains.dart';
import '../../wallet/own_wallet.dart';
import '../common.dart';

/// Asks the person to approve [q]: true where they pressed to send. [name] is whom it is for, where it is a friend.
Future<bool> approveOwnSend(BuildContext context, OwnSendQuote q, {String? name}) async {
  var yes = false;
  final amount = q.asset.amount(q.value);
  await showChoices(
    context,
    title: switch (q.call) {
      'withdraw' => 'Claim {amount} into your Uplink wallet?'.tf({'amount': amount}),
      'deposit' => 'Deposit {amount} into Uplink?'.tf({'amount': amount}),
      // A paid circle's (lib/ui/circles/circle_paid.dart): letting its pass take the price, paying, and setting the price.
      'allow' => 'Allow paying {amount} for {name}?'.tf({'amount': amount, 'name': name ?? ''}),
      'pay' => 'Pay {amount} for {name}?'.tf({'amount': amount, 'name': name ?? ''}),
      'terms' => 'Set {name}\'s price on the network?'.tf({'name': name ?? ''}),
      'collect' => 'Collect for posts in {name}?'.tf({'name': name ?? ''}),
      'leave' => 'Ask for your balance in {name} back?'.tf({'name': name ?? ''}),
      'takeback' => 'Take your balance in {name} back?'.tf({'name': name ?? ''}),
      _ => name == null ? 'Send {amount}?'.tf({'amount': amount}) : 'Send {amount} to {name}?'.tf({'amount': amount, 'name': name}),
    },
    header: OwnSendSummary(quote: q, name: name),
    choices: [
      Choice(q.call == null ? 'Approve and send'.t : 'Approve'.t, Lucide.send, () => yes = true, hint: switch (q.call) {
          'withdraw' || 'terms' || 'collect' || 'takeback' => 'Your Uplink wallet pays the network\'s fee.'.t,
          'leave' => 'Posting there stops now. In a week the rest comes back to this wallet, less what the owner collects for posts you already made.'.t,
          'allow' => 'Nothing moves yet: this lets the circle\'s pass take it when you pay.'.t,
          _ => 'From your Uplink wallet. A transfer can\'t be taken back.'.t,
        }),
    ],
  );
  return yes;
}

/// What the approval says: to whom (the whole address), how much, the fee, and what that leaves.
class OwnSendSummary extends StatelessWidget {
  const OwnSendSummary({super.key, required this.quote, this.name});
  final OwnSendQuote quote;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final q = quote;
    final mon = WalletAsset.nativeOf(q.asset.chain);
    final label = pageText(t, t.fontSize('xs'), weight: 'medium', color: t.color('app-ink-3'));
    final value = pageText(t, t.fontSize('sm'), color: t.color('app-ink'));
    Widget row(String what, Widget said, {Key? key}) => Padding(
          key: key,
          padding: EdgeInsets.only(bottom: t.space(2)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(what, style: label), SizedBox(height: 2), said]),
        );
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(1), t.space(4), t.space(2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        row('To'.t, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (q.call == 'deposit')
            Text('Your Stardust in Uplink'.t, key: const ValueKey('own-send-to-app'), style: value)
          else if (q.call == 'withdraw')
            Text('Your Uplink wallet'.t, style: value),
          if (name != null) Text(name!, style: value),
          if (q.call != 'deposit')
          // An address reads left to right in every language.
          Directionality(textDirection: TextDirection.ltr, child: Text(q.to, key: const ValueKey('own-send-to'), style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-2'), mono: true))),
        ])),
        row('Amount'.t, Text(q.asset.amount(q.value), key: const ValueKey('own-send-amount'), style: value)),
        row(
          'Network fee'.t,
          Text('About {fee}, at most {most}'.tf({'fee': '${coinsAbout(q.fee, most: 6)} ${mon.symbol}', 'most': '${coinsAbout(q.mostFee, most: 6)} ${mon.symbol}'}), key: const ValueKey('own-send-fee'), style: value),
        ),
        row('On'.t, Text('{network}, from your Uplink wallet'.tf({'network': q.asset.chain.name}), style: value)),
      ]),
    );
  }
}
