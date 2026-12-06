import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../app_state.dart';
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../desktop/ui/qr.dart';
import '../friends/buddies.dart';
import '../friends/safety_number.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../sms.dart';
import 'common.dart';

/// The safety number with a friend by username (lib/friends/safety_number.dart; docs/COMPROMISE_RECOVERY.md, stage 0):
/// the sixty digits and their QR code, a way to scan the friend's code where the phone has a camera for it, and the
/// mark that says they were compared. [onChanged] is called after the mark changes. Nothing is shown where this
/// account's own key isn't known here (a computer showing its phone's friends).
///
/// With [onPick], this is one claimant of a friend whose old keys were moved twice (lib/net/moves.dart): instead of the
/// mark, a choice says these are the friend's keys, and a matching scan says so too.
Future<void> showFriendSafetyNumber(BuildContext context, Buddy friend, {VoidCallback? onChanged, VoidCallback? onPick}) async {
  final me = Buddies.instance.me;
  final digits = me == null ? null : SafetyNumber.of(myId: me.id, myKey: me.key, theirId: friend.id, theirKey: friend.key);
  if (digits == null) return;
  final app = AppState.of(context);
  final name = friend.name.isEmpty ? friend.username : friend.name;
  final verified = SafetyNumber.verified(app, id: friend.id, key: friend.key);
  void mark(bool on) {
    SafetyNumber.setVerified(app, id: friend.id, key: friend.key, on: on);
    onChanged?.call();
  }

  Future<void> scan() async {
    final r = await Sms.instance.scanPairingCode();
    if (!context.mounted) return;
    if (r.denied) {
      toast(context, 'The camera was refused. Compare the digits instead, or allow the camera on Android\'s page for the app.'.t, tone: GlacierToastTone.danger);
      return;
    }
    final text = r.text;
    if (text == null) return;
    switch (SafetyNumber.compare(text, digits)) {
      case SafetyScan.same:
        if (onPick != null) return onPick();
        mark(true);
        toast(context, 'They match: {name} is verified.'.tf({'name': name}));
      case SafetyScan.other:
        toast(context, 'They don\'t match. Someone may be in the middle: check with {name} in person before trusting this conversation.'.tf({'name': name}), tone: GlacierToastTone.danger);
      case SafetyScan.notOne:
        toast(context, 'That isn\'t a safety number\'s code.'.t, tone: GlacierToastTone.danger);
    }
  }

  await showChoices(
    context,
    title: 'Safety number with {name}'.tf({'name': name}),
    header: FriendSafetyNumber(digits: digits, name: name),
    choices: [
      if (onPick != null)
        Choice('They match: these are {name}\'s'.tf({'name': name}), Lucide.shieldCheck, onPick)
      else
        Choice(verified ? 'Mark as not verified'.t : 'They match: mark as verified'.t, verified ? Lucide.x : Lucide.shieldCheck, () => mark(!verified)),
      if (canScanSafetyCode) Choice('Scan their code'.t, LucideMore.qrCode, () => scan()),
    ],
  );
}

/// Whether this device can scan the other phone's code: Android's camera screen, the one pairing a computer uses.
bool get canScanSafetyCode => !kIsWeb && defaultTargetPlatform == TargetPlatform.android && Sms.can('deskScan');

/// The sixty digits in three rows of four groups, large enough to read aloud, their QR code, and what to do with them.
class FriendSafetyNumber extends StatelessWidget {
  const FriendSafetyNumber({super.key, required this.digits, required this.name});
  final String digits;
  final String name;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final groups = SafetyNumber.groups(digits);
    final rows = [for (var i = 0; i < groups.length; i += 4) groups.skip(i).take(4).join('  ')];
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Semantics(
          label: '${'Safety number'.t}: ${groups.join(', ')}',
          child: ExcludeSemantics(
            child: Container(
              key: const ValueKey('friend-safety-digits'),
              padding: EdgeInsets.symmetric(vertical: t.space(3)),
              decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.radius('md'))),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // Digits read left to right in every language, the mirrored ones too.
                for (final row in rows)
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(row, textAlign: TextAlign.center, style: pageText(t, t.lenOf('1.125rem'), weight: 'semibold', mono: true, color: t.color('app-ink'), height: 1.5)),
                  ),
              ]),
            ),
          ),
        ),
        SizedBox(height: t.space(3)),
        Center(child: QrView(data: SafetyNumber.code(digits), size: 168, label: 'The safety number, as a QR code'.t)),
        SizedBox(height: t.space(3)),
        Text(
          'Compare it with {name}\'s, in person or on a call you trust, or scan their code. They find it in your conversation\'s settings. The same digits on both phones mean nobody swapped a key on the way.'.tf({'name': name}),
          style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4),
        ),
      ]),
    );
  }
}

/// A friend whose old keys were moved twice, to two different new keys (lib/net/moves.dart; docs/COMPROMISE_RECOVERY.md,
/// section 5): each claimant's safety number to compare, and, once one matches, that one becomes the friend and the
/// others are blocked.
Future<void> showContestedFriend(BuildContext context, Buddy friend, {Buddies? buddies}) async {
  final list = buddies ?? Buddies.instance;
  final claims = list.claimsFor(friend);
  final name = friend.name.isEmpty ? friend.username : friend.name;
  await showChoices(
    context,
    title: '{name}\'s old keys were moved twice'.tf({'name': name}),
    choices: [
      for (var i = 0; i < claims.length; i++)
        Choice('Compare new keys {n}'.tf({'n': i + 1}), Lucide.hash, () async {
          await showFriendSafetyNumber(context, list.claimant(friend, claims[i]), onPick: () async {
            await list.chooseMove(friend, claims[i].id);
            if (context.mounted) toast(context, '{name} is on the keys you compared. The others are blocked.'.tf({'name': name}));
          });
        }),
    ],
  );
}
