/// Referring a friend (Matt, 2026-12-08: "build a refferal system into the app so people can refer a friend and if that
/// friend joins the app they get a small bit of stardust if they join and are active for 15 days they get more and if
/// they save their phone number they get even more to prevent gaming the system").
///
/// The relay keeps it all (relay/lib/referrals.dart): each person with a verified number has a code; a friend enters
/// it in their first week; the one who referred gets 50, then 200 at 15 active days, then 500 when the friend verifies
/// a number of their own, the first two locked until then. Here: the code to share, a place to enter a friend's, and
/// each friend with what they brought. Everything a friend brings spends in the app and is never withdrawn.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../friends/add_link.dart' show addMeLink;
import '../me/me.dart';
import '../net/net.dart';
import '../net/relay_choice.dart' show relayHostForLinks;
import '../platform_info.dart';
import '../sms.dart' show Sms;
import 'common.dart';
import 'market/market_forms.dart' show openSettingsMe;
import 'souls.dart' show stardustGold;

/// The words a refusal of a code is said in (relay/lib/referrals.dart's claim).
String referralErrorWords(String? code) => switch (code) {
  'code' => 'No one has that code. Check it and try again.'.t,
  'self' => 'That\'s your own code.'.t,
  'already' => 'You already entered a friend\'s code.'.t,
  'late' => 'A friend\'s code can only be entered in your account\'s first week.'.t,
  'no_name' => 'Choose a username first.'.t,
  _ => 'That code couldn\'t be used.'.t,
};

/// What a friend's code is shared with.
String referralShareWords(String code) => 'Join me on Uplink, the private messenger: https://satellite.im. When you sign up, enter my invite code: {code}'.tf({'code': code});

class ReferralPage extends StatefulWidget {
  const ReferralPage({super.key});

  @override
  State<ReferralPage> createState() => _ReferralPageState();
}

class _ReferralPageState extends State<ReferralPage> {
  final _code = TextEditingController();
  Map<String, dynamic>? _standing;
  String? _problem;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await Me.instance.referral();
      if (mounted) setState(() => _standing = s);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _claim() async {
    final typed = _code.text.trim();
    if (typed.isEmpty) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final s = await Me.instance.claimReferral(typed);
      if (!mounted) return;
      setState(() {
        _standing = s;
        if (s['claimed'] != true) _problem = referralErrorWords(s['err'] as String?);
      });
    } catch (_) {
      if (mounted) setState(() => _problem = 'The relay server did not answer.'.t);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendWords(Map f, Map amounts) {
    final days = f['days'] is int ? f['days'] as int : 0;
    final need = amounts['days'] is int ? amounts['days'] as int : 15;
    return switch (f['state']) {
      'confirmed' => f['active'] == true ? 'Joined, active for {need} days, number verified'.tf({'need': '$need'}) : 'Joined, number verified, active {days} of {need} days'.tf({'days': '$days', 'need': '$need'}),
      'dropped' => 'Not counted: no new phone number was verified in time'.t,
      _ => 'Joined, active {days} of {need} days, number not verified yet'.tf({'days': '$days', 'need': '$need'}),
    };
  }

  List<Widget> _body(Tokens t) {
    final s = _standing;
    final gap = SizedBox(height: t.space(5));
    final style = pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink-2'));
    if (s == null) {
      return [
        PaneSection(children: [
          SettingRow(
            key: const ValueKey('referral-loading'),
            icon: AppIcon(Lucide.userPlus, size: 18),
            label: _failed ? 'The relay server can\'t be reached right now.'.t : 'Loading…'.t,
            onPress: _failed
                ? () {
                    setState(() => _failed = false);
                    unawaited(_load());
                  }
                : null,
          ),
        ]),
      ];
    }
    if (s['off'] == true) {
      return [
        PaneSection(
          title: 'Invite friends',
          description: const Tr('Inviting friends for Stardust isn\'t on for this relay server.'),
          children: const [],
        ),
      ];
    }
    final amounts = s['amounts'] is Map ? s['amounts'] as Map : const {};
    final join = amounts['join'] ?? 50, active = amounts['active'] ?? 200, phone = amounts['phone'] ?? 500, days = amounts['days'] ?? 15;
    final code = s['code'] as String?;
    final friends = [for (final f in (s['friends'] as List? ?? const [])) if (f is Map) f];
    return [
      PaneSection(
        title: 'Invite friends, get Stardust',
        description: Text(
          'When a friend joins with your code you get {join} Stardust, {active} more once they\'ve been active for {days} days, and {phone} more when they verify their phone number. It stays locked until they verify their number, and it spends in the app.'.tf({
            'join': '$join',
            'active': '$active',
            'days': '$days',
            'phone': '$phone',
          }),
        ),
        children: [
          if (code == null)
            SettingRow(
              key: const ValueKey('referral-need-phone'),
              icon: AppIcon(Lucide.phone, size: 18),
              label: 'Verify your phone number to get your code',
              hint: const Tr('One number, one code: it keeps the rewards for real people.'),
              onPress: () => openSettingsMe(context),
            )
          else ...[
            SettingRow(
              key: const ValueKey('referral-code'),
              icon: AppIcon(Lucide.ticket, size: 18, color: stardustGold(t)),
              label: 'Your code',
              value: Text(code, key: const ValueKey('referral-code-value'), style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink'))),
            ),
            SettingRow(
              key: const ValueKey('referral-copy'),
              icon: AppIcon(Lucide.copy, size: 18),
              label: 'Copy the invite',
              onPress: () {
                unawaited(Clipboard.setData(ClipboardData(text: referralShareWords(code))));
                toast(context, 'Copied.'.t);
              },
            ),
            if (PlatformInfo.isAndroid || PlatformInfo.isIOS)
              SettingRow(
                key: const ValueKey('referral-share'),
                icon: AppIcon(Lucide.share2, size: 18),
                label: 'Share the invite',
                onPress: () => unawaited(Sms.instance.shareText('Uplink', referralShareWords(code)).catchError((_) {})),
              ),
          ],
        ],
      ),
      if (s['canClaim'] == true) ...[
        gap,
        PaneSection(
          title: 'Were you invited?',
          description: const Tr('Enter your friend\'s code in your first week, and they get Stardust for bringing you.'),
          children: [
            SettingRowBox(
              child: GlacierInput(
                key: const ValueKey('referral-enter'),
                controller: _code,
                placeholder: 'ABCD2345',
                ariaLabel: 'Your friend\'s code'.t,
                maxLength: 80,
                disabled: _busy,
                onSubmitted: (_) => unawaited(_claim()),
              ),
            ),
            SettingRow(
              key: const ValueKey('referral-enter-go'),
              icon: AppIcon(Lucide.check, size: 18),
              label: _busy ? 'Working…'.t : 'Use this code'.t,
              hint: _problem == null ? null : Text(_problem!, key: const ValueKey('referral-problem')),
              disabled: _busy,
              onPress: _busy ? null : () => unawaited(_claim()),
            ),
          ],
        ),
      ] else if (s['by'] is String) ...[
        gap,
        PaneSection(children: [
          SettingRow(
            key: const ValueKey('referral-by'),
            icon: AppIcon(Lucide.userCheck, size: 18),
            label: (s['by'] as String).isEmpty ? 'A friend invited you'.t : 'Invited by {name}'.tf({'name': '@${s['by']}'}),
          ),
        ]),
      ],
      gap,
      PaneSection(
        title: 'Your friends',
        description: friends.isEmpty ? const Tr('No one has joined with your code yet.') : null,
        children: [
          SettingRow(
            key: const ValueKey('referral-earned'),
            icon: AppIcon(Lucide.sparkles, size: 18, color: stardustGold(t)),
            label: 'Stardust from friends',
            value: Text('${s['earned'] ?? 0}', style: style),
          ),
          SettingRow(
            key: const ValueKey('referral-locked'),
            icon: AppIcon(Lucide.lock, size: 18),
            label: 'Locked until they verify their number',
            value: Text('${s['locked'] ?? 0}', style: style),
          ),
          for (final (i, f) in friends.indexed)
            SettingRow(
              key: ValueKey('referral-friend-$i'),
              icon: AppIcon(f['state'] == 'confirmed' ? Lucide.circleCheck : (f['state'] == 'dropped' ? Lucide.circleX : Lucide.clock), size: 18),
              label: (f['name'] is String && (f['name'] as String).isNotEmpty) ? '@${f['name']}' : 'A friend'.t,
              hint: Text(_friendWords(f, amounts)),
              value: Text(f['state'] == 'confirmed' ? '+${f['earned']}' : (f['state'] == 'dropped' ? '0' : '${f['locked']}'), style: style),
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GhostPage(
      title: 'Invite friends'.t,
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: LayoutBuilder(
          builder: (context, box) {
            final side = math.max(t.space(4), (box.maxWidth - 640) / 2);
            return ListView(
              padding: EdgeInsetsDirectional.fromSTEB(side, t.space(3), side, t.space(8) + MediaQuery.paddingOf(context).bottom),
              children: _body(t),
            );
          },
        ),
      ),
    );
  }
}

/// The invite link: this person's add-me link (lib/friends/add_link.dart) carrying their invite code, so a friend who
/// opens it is asked to add them, and the same link pasted where a code goes is the code ([Referrals.tidyCode] reads
/// `?ref=`).
String referralLink(String username, String code, {String? id, String? relay}) {
  final link = addMeLink(username, id: id, relay: relay);
  final hash = link.indexOf('#');
  return hash < 0 ? '$link?ref=$code' : '${link.substring(0, hash)}?ref=$code${link.substring(hash)}';
}

/// The Friends page's card (Matt, 2026-12-08: "on the friends page show a card for your affiliate code and the invite
/// link"): your invite code and invite link, each to copy, the way to share them, and Invite friends for the rest.
/// Until a phone number is verified, the way to get a code.
class InviteCodeCard extends StatefulWidget {
  const InviteCodeCard({super.key, this.standing});

  /// For a test: what the relay said; asked of it otherwise.
  final Map<String, dynamic>? standing;

  @override
  State<InviteCodeCard> createState() => _InviteCodeCardState();
}

class _InviteCodeCardState extends State<InviteCodeCard> {
  Map<String, dynamic>? _s;

  @override
  void initState() {
    super.initState();
    _s = widget.standing;
    if (_s == null) {
      unawaited(Me.instance.referral().then((s) {
        if (mounted) setState(() => _s = s);
      }, onError: (_) {}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = _s;
    final username = Me.instance.username;
    // Nothing until the relay has answered, and nothing where referrals are off or there is no username to link.
    if (s == null || s['off'] == true || username == null) return const SizedBox.shrink();
    final code = s['code'] as String?;
    final link = code == null ? null : referralLink(username, code, id: Net.instance.id, relay: relayHostForLinks(Net.instance.hubUrl));
    final a = s['amounts'] is Map ? s['amounts'] as Map : const {};
    void copy(String text) {
      unawaited(Clipboard.setData(ClipboardData(text: text)));
      toast(context, 'Copied.'.t);
    }

    return Padding(
      key: const ValueKey('invite-card'),
      padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(1), t.space(4), t.space(3)),
      child: PaneSection(
        title: 'Invite friends',
        description: Text(
          'Friends who join with your code bring you up to {total} Stardust each.'.tf({'total': '${(a['join'] ?? 50) + (a['active'] ?? 200) + (a['phone'] ?? 500)}'}),
        ),
        children: [
          if (code == null || link == null)
            SettingRow(
              key: const ValueKey('invite-card-need-phone'),
              icon: AppIcon(Lucide.phone, size: 18),
              label: 'Verify your phone number to get your code',
              onPress: () => openSettingsMe(context),
            )
          else ...[
            SettingRow(
              key: const ValueKey('invite-card-code'),
              icon: AppIcon(Lucide.ticket, size: 18, color: stardustGold(t)),
              label: 'Your invite code',
              value: Text(code, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink'))),
              onPress: () => copy(code),
            ),
            SettingRow(
              key: const ValueKey('invite-card-link'),
              icon: AppIcon(Lucide.link, size: 18),
              label: 'Your invite link',
              hint: Text(link, maxLines: 1, overflow: TextOverflow.ellipsis),
              value: const Tr('Copy'),
              onPress: () => copy(link),
            ),
            if (PlatformInfo.isAndroid || PlatformInfo.isIOS)
              SettingRow(
                key: const ValueKey('invite-card-share'),
                icon: AppIcon(Lucide.share2, size: 18),
                label: 'Share the invite',
                onPress: () => unawaited(Sms.instance.shareText('Uplink', '${referralShareWords(code)}\n$link').catchError((_) {})),
              ),
          ],
          SettingRow(
            key: const ValueKey('invite-card-open'),
            icon: AppIcon(Lucide.userPlus, size: 18),
            label: 'Friends you\'ve invited',
            onPress: () => unawaited(push<void>(context, (_) => const ReferralPage())),
          ),
        ],
      ),
    );
  }
}
