import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey, TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../friends/buddies.dart';
import '../kit/settings_kit.dart';
import '../inbox/inbox.dart' show InboxPresence;
import '../kit/settings_type.dart';
import '../me/me.dart';
import '../me/name_chain.dart' show NameChainVerdict;
import '../me/picture_make.dart';
import '../me/pictures.dart';
import '../sms.dart' show Sms;
import 'circles/circle_picture.dart' show pickProfilePicture;
import 'dialup/bevel.dart' show isBevelChrome;
import 'add_me.dart';
import 'identity_ui.dart';
import 'own_links_ui.dart';
import 'vouches_ui.dart';
import 'common.dart';
import 'cosmetics_picker.dart';
import 'shell.dart' show AppShell;
import '../me/cosmetics.dart' show CosmeticKind;
import 'shop_page.dart' show ShopCta;
import 'profile_card.dart' show ProfileFace;
import 'sign_up_from.dart';
import 'special_badges.dart';
import 'username_friends.dart' show acceptRequest, requestLine;
import '../kit/semantic_colors.dart';
import '../l10n/words.dart';

/// Whether your profile is open to edit (openProfileEditor): the rail's bubble is lit while it is.
final profileEditorOpen = ValueNotifier<bool>(false);

/// Opens your profile to edit: the one way there, from the rail's bubble, Settings › Me, your own card and a pack's
/// Customize alike (Matt, 2026-12-03: "Unify the edit profile right now there are two different pages that open,
/// additionally make it a modal on desktop and fullscreen on mobile"). In a wide window it is a window of its own over
/// the app, with Your look beside it where there is room (ProfileModal); on a phone, or a window as narrow as one, a
/// page over the whole screen, risen from its foot. Over everything either way, never in the list's column. Already
/// open, nothing more is opened.
Future<void> openProfileEditor(BuildContext context) async {
  if (profileEditorOpen.value) return;
  final nav = Navigator.of(context, rootNavigator: true);
  final wide = MediaQuery.sizeOf(context).width >= AppShell.wideAt;
  final still = isBevelChrome(context.tokens);
  profileEditorOpen.value = true;
  try {
    if (wide) {
      await nav.push<void>(PageRouteBuilder<void>(
        opaque: false,
        barrierDismissible: true,
        barrierColor: context.tokens.sheetScrim,
        barrierLabel: 'Close',
        transitionDuration: still ? Duration.zero : const Duration(milliseconds: 200),
        reverseTransitionDuration: still ? Duration.zero : const Duration(milliseconds: 150),
        pageBuilder: (context, _, _) => const ProfileModal(),
        transitionsBuilder: (context, a, _, child) {
          final eased = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
          return FadeTransition(opacity: eased, child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(eased), child: child));
        },
      ));
    } else {
      await nav.push<void>(PageRouteBuilder<void>(
        transitionDuration: still ? Duration.zero : const Duration(milliseconds: 260),
        reverseTransitionDuration: still ? Duration.zero : const Duration(milliseconds: 220),
        pageBuilder: (context, _, _) => ProfileScreen(onClose: () => Navigator.of(context).maybePop()),
        transitionsBuilder: (context, a, _, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic)),
          child: child,
        ),
      ));
    }
  } finally {
    profileEditorOpen.value = false;
  }
}

/// Your profile in a window of its own over the app (openProfileEditor, in a wide window): the page on one side, Your
/// look beside it where the window has room, a cross to close it, and a press outside or Escape closing it too. What
/// the page opens (the shop, a kind's pieces) opens in its place in the window, with the way back to it.
class ProfileModal extends StatefulWidget {
  const ProfileModal({super.key});

  /// How wide the window must be to have Your look beside the page.
  static const lookFrom = 900.0;

  @override
  State<ProfileModal> createState() => _ProfileModalState();
}

class _ProfileModalState extends State<ProfileModal> {
  final _look = ValueNotifier<(CosmeticKind?, int)>((null, 0));
  final _pages = GlobalKey<NavigatorState>();

  @override
  void dispose() {
    _look.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).maybePop();

  /// Back a page in the window, or closed where the profile is the page shown.
  Future<void> _back() async {
    final pages = _pages.currentState;
    if (pages != null && await pages.maybePop()) return;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final look = MediaQuery.sizeOf(context).width >= ProfileModal.lookFrom;
    final radius = BorderRadius.circular(t.radius('xl'));
    final page = PopScope(
      // A page opened over the profile in the window goes back to it first.
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) unawaited(_back());
      },
      child: Navigator(
        key: _pages,
        onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (context, _, _) => ProfileScreen(onClose: _close)),
      ),
    );
    final window = Container(
      key: const ValueKey('profile-modal'),
      decoration: BoxDecoration(
        color: t.color('glacier-bg'),
        borderRadius: radius,
        border: Border.all(color: t.color('glacier-border-subtle'), width: t.len('glacier-hairline')),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 40, offset: Offset(0, 16))],
      ),
      child: ClipRRect(
        borderRadius: radius,
        // The window's own edges, not the screen's: no room kept for a status bar or the window's buttons.
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          removeBottom: true,
          removeLeft: true,
          removeRight: true,
          child: LookHost(
            at: _look,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: page),
              if (look) ...[
                Container(width: t.len('glacier-hairline'), color: t.color('app-rule')),
                SizedBox(
                  width: t.lenOf('22rem'),
                  child: ValueListenableBuilder(valueListenable: _look, builder: (context, at, _) => LookAside(at: at.$1, asked: at.$2)),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
    // Escape goes back a page in the window, or closes it, wherever the keyboard is in it.
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
        unawaited(_back());
        return KeyEventResult.handled;
      },
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(t.space(6)),
            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: t.lenOf(look ? '60rem' : '38rem'), maxHeight: t.lenOf('56rem')), child: window),
          ),
        ),
      ),
    );
  }
}

/// Your profile on Uplink (Matt, 2026-11-14: "create a profile and username under "me" to register a
/// username and add friends on the platform"): a username people find you by, held on the relay server's directory
/// (only its scrambled form is kept there), and a name and a line about you, which go to your friends alone.
class ProfileScreen extends StatefulWidget implements UsagePage {
  const ProfileScreen({super.key, this.onClose});

  /// Closes it, from a cross in its bar, where it was opened to edit (openProfileEditor); the way back otherwise.
  final VoidCallback? onClose;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'profile';

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _username = TextEditingController(text: Me.instance.username ?? '');
  late final _name = TextEditingController(text: Me.instance.displayName);
  late final _bio = TextEditingController(text: Me.instance.bio);
  late final _status = TextEditingController(text: Me.instance.status);
  String? _problem;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Your look beside the page, where the window has room for it (Matt, 2026-12-02: "update the profile page editing
    // to include an aside to change things like the frames and nameplates"): changed there while this page shows it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) openLookAside(context);
    });
  }

  @override
  void dispose() {
    _username.dispose();
    _name.dispose();
    _bio.dispose();
    _status.dispose();
    super.dispose();
  }

  /// Claims the username typed on the relay server's directory; nothing is asked where it is already this one.
  Future<void> _claim() async {
    final want = tidyHandle(_username.text);
    if (!Me.goodUsername(want)) {
      setState(() => _problem = 'A username is 3 to 20 letters, numbers, dots or underscores.');
      return;
    }
    if (want == Me.instance.username) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await Me.instance.claimUsername(want);
      if (mounted) toast(context, 'You\'re @$want');
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Fills the fields from a profile brought in from elsewhere; a line about you already written is kept.
  void _fill(SignUpProfile p) {
    setState(() {
      if (p.username.isNotEmpty) _username.text = p.username;
      if (p.name.isNotEmpty) _name.text = p.name;
      if (p.status.isNotEmpty) _status.text = p.status;
      if (p.bio.isNotEmpty && _bio.text.trim().isEmpty) _bio.text = p.bio;
    });
    if (p.picture != null) Me.instance.setPicture(p.picture);
    toast(context, 'Filled in from ${p.from}. Claim the username and save to keep it.');
  }

  void _saveProfile() {
    final me = Me.instance;
    if (_name.text.trim() == me.displayName && _bio.text.trim() == me.bio && _status.text.trim() == me.status) return;
    me.setProfile(displayName: _name.text, bio: _bio.text, status: _status.text);
    _status.text = me.status;
    Buddies.instance.shareProfile();
    toast(context, 'Saved. Your friends will see it.');
  }

  /// A picture chosen, made square and sharp (lib/me/picture_make.dart), kept and sent to friends at once.
  Future<void> _choosePicture() async {
    final picked = await pickProfilePicture(context);
    if (picked == null) return;
    Me.instance.setPicture(picked);
    Buddies.instance.shareProfile();
    if (mounted) toast(context, 'Your picture is set. Your friends will see it.');
  }

  void _removePicture() {
    Me.instance.setPicture(null);
    Buddies.instance.shareProfile();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = Me.instance;
    Widget field(TextEditingController c, String placeholder, String label, {ValueChanged<String>? onSubmitted, TextCapitalization caps = TextCapitalization.sentences}) => SettingRowBox(
          child: GlacierInput(
            controller: c,
            placeholder: placeholder,
            ariaLabel: label,
            autoCorrect: false,
            autoCapitalize: caps,
            size: GlacierFieldSize.md,
            onSubmitted: onSubmitted,
          ),
        );
    return GhostPage(
      title: 'Profile',
      back: widget.onClose == null,
      bigTitle: widget.onClose == null ? null : false,
      actions: [if (widget.onClose != null) IconTap(key: const ValueKey('profile-close'), icon: Lucide.x, label: 'Close', onPressed: widget.onClose)],
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: ListenableBuilder(
          listenable: me,
          builder: (context, _) => ListView(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              // Before a username is claimed, the profile can be filled in from an account the person has (Matt,
              // 2026-11-19: "add a sign up with discord sign up with telegram or signal option"): the username, name
              // and status put in the fields to look over, the picture set.
              if (me.username == null) ...[
                SignUpFromSection(onFilled: _fill),
                SizedBox(height: t.space(6)),
              ],
              PaneSection(
                title: 'Username',
                description: Text(usernameWords(me.username, taken: me.nameTaken)),
                footer: _problem == null ? null : Text(_problem!, style: TextStyle(color: t.danger)),
                children: [
                  field(_username, 'username', 'Username', onSubmitted: (_) => _claim(), caps: TextCapitalization.none),
                  SettingRow(
                    icon: AppIcon(Lucide.atSign, size: 18),
                    label: _busy ? 'Checking…' : me.username == null ? 'Claim this username' : 'Change my username',
                    disabled: _busy || !me.ready,
                    onPress: _claim,
                  ),
                  if (!me.ready) SettingRow(label: 'The relay server isn\'t connected (Settings › Routes).', disabled: true),
                  // Usernames as records on Monad (lib/me/name_chain.dart): where this one stands there.
                  if (me.ownChain != null)
                    SettingRow(
                      icon: AppIcon(me.ownChain == 'on' ? Lucide.check : Lucide.clock, size: 18),
                      label: chainWords(me.ownChain!),
                      disabled: true,
                    ),
                ],
              ),
              SizedBox(height: t.space(6)),
              // Matt, 2026-11-19: "build a profile section in the app that allows us to set profile pictures and status
              // messages".
              // Not in a browser, which can't choose a picture yet (Sms.browser).
              if (!Sms.browser) PaneSection(
                title: 'Picture',
                description: const Tr('Shown to your friends, and to people in your spaces and circles who open your profile.'),
                children: [
                  SettingRow(
                    icon: ProfileFace(key: const ValueKey('profile-picture'), name: me.shownName, picture: me.pictureOwn, size: 40),
                    label: me.picture.isEmpty ? 'Choose a picture' : 'Change your picture',
                    onPress: () => _choosePicture(),
                  ),
                  if (me.picture.isNotEmpty) SettingRow(icon: AppIcon(Lucide.trash2, size: 18), label: 'Remove your picture', onPress: _removePicture),
                  // The pictures you had before, to go back to (Matt, 2026-11-25: "store previous profile pictures so
                  // you can roll back easily").
                  if (me.picturesPast.isNotEmpty) const SettingRowBox(child: PastPictures()),
                ],
              ),
              SizedBox(height: t.space(6)),
              // How you are shown (GMFB-34): Online, Away, Busy or Invisible, as Discord has them.
              PaneSection(
                title: 'Show me as',
                description: const Tr('What friends and contacts see on your picture. Invisible looks offline; you can still send and get messages.'),
                children: [
                  for (final (mode, label, hint) in const [
                    ('online', 'Online', 'Green while you use the app, away when you put it away'),
                    ('away', 'Away', 'Away all the time'),
                    ('busy', 'Busy', 'A red mark, so people know you\'re heads down'),
                    ('invisible', 'Invisible', 'Shown as offline'),
                  ])
                    SettingRow(
                      key: ValueKey('presence-mode-$mode'),
                      icon: ModeMark(mode: mode),
                      label: label,
                      hint: Text(hint),
                      control: me.presenceMode == mode ? AppIcon(Lucide.check, size: 18, color: t.color('app-ink')) : null,
                      onPress: () => me.setPresenceMode(mode),
                    ),
                ],
              ),
              SizedBox(height: t.space(6)),
              // The shop, where Stardust buys name effects (lib/ui/shop_page.dart; Matt, 2026-11-30: "a shop area in the
              // app that can be accessed from the profile page via a CTA button").
              const ShopCta(),
              SizedBox(height: t.space(4)),
              // What the profile wears (GMFB-34): a banner, ready-made or a picture of your own, and a name effect.
              const CosmeticsSection(),
              SizedBox(height: t.space(6)),
              const BadgeSection(),
              SizedBox(height: t.space(6)),
              PaneSection(
                title: 'What friends see',
                description: const Tr('Sent to your friends only, never to the relay server. Your status shows in spaces and circles too.'),
                children: [
                  field(_name, 'Your name', 'Name'),
                  field(_status, 'A status: what you\'re up to', 'Status'),
                  field(_bio, 'A line about you', 'About'),
                  SettingRow(
                    icon: AppIcon(Lucide.link, size: 18),
                    label: 'Show friends my number and linked accounts',
                    hint: Text(me.links.isEmpty ? 'None linked yet (Settings › Me).' : 'On your profile card, for friends only.'),
                    control: GlacierSwitch(
                      checked: me.shareLinks,
                      onCheckedChange: (v) {
                        me.setShareLinks(v);
                        Buddies.instance.shareProfile();
                      },
                      ariaLabel: 'Show friends my number and linked accounts',
                    ),
                  ),
                  SettingRow(icon: AppIcon(Lucide.check, size: 18), label: 'Save', onPress: _saveProfile),
                ],
              ),
              SizedBox(height: t.space(6)),
              // Links of your own, shown on your card to friends as what you say (GMFB-34).
              const OwnLinksSection(),
              SizedBox(height: t.space(6)),
              // The account's key as a did:key, and statements signed with it (GMFB-33).
              const AccountKeySection(),
              // Friends' vouches that this account is really this person, and whether friends are shown them.
              if (Buddies.instance.vouchesHere) ...[
                SizedBox(height: t.space(6)),
                const VouchesSection(),
              ],
              if (me.username != null) ...[
                SizedBox(height: t.space(6)),
                // A link and QR code that open a friend request to you (GMFB-34).
                AddMeSection(username: me.username!),
                SizedBox(height: t.space(6)),
                PaneSection(children: [
                  SettingRow(
                    icon: AppIcon(Lucide.trash2, size: 18),
                    label: 'Give up @${me.username}',
                    hint: const Tr('Anyone can take it after. Your friends stay your friends.'),
                    onPress: () => showChoices(context, title: 'Give up @${me.username}?', choices: [
                      Choice('Give it up', Lucide.trash2, () async {
                        try {
                          await me.releaseUsername();
                          _username.clear();
                        } catch (e) {
                          if (context.mounted) toast(context, '$e', tone: GlacierToastTone.danger);
                        }
                      }, danger: true),
                    ]),
                  ),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Friends by username: add someone, answer who asked, and the friends you have.
class BuddiesScreen extends StatefulWidget implements UsagePage {
  const BuddiesScreen({super.key});

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'friends';

  @override
  State<BuddiesScreen> createState() => _BuddiesScreenState();
}

class _BuddiesScreenState extends State<BuddiesScreen> {
  final _who = TextEditingController();
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _who.dispose();
    super.dispose();
  }

  /// Asks the username typed to be a friend, and says whether they are one now or were only asked.
  Future<void> _add() async {
    final name = tidyHandle(_who.text);
    if (!Me.goodUsername(name)) {
      setState(() => _problem = 'Type their username, like @maya.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final b = await Buddies.instance.add(name);
      _who.clear();
      if (mounted) toast(context, b.state == 'yes' ? 'You and @$name are friends' : 'Asked @$name');
      if (mounted) chainWarning(context, name);
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final b = Buddies.instance;
    return GhostPage(
      title: 'Friends',
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: ListenableBuilder(
          listenable: Listenable.merge([b, Me.instance]),
          builder: (context, _) => ListView(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              if (Me.instance.username == null)
                SettingsCallout(child: const Tr('Choose a username first (Settings › Me › Profile), so friends know it\'s you.'))
              else
                PaneSection(
                  title: 'Add a friend',
                  footer: _problem == null ? null : Text(_problem!, style: TextStyle(color: t.danger)),
                  children: [
                    SettingRowBox(
                      child: GlacierInput(
                        controller: _who,
                        placeholder: '@username'.t,
                        ariaLabel: 'Their username',
                        autoCorrect: false,
                        autoCapitalize: TextCapitalization.none,
                        size: GlacierFieldSize.md,
                        onSubmitted: (_) => _add(),
                      ),
                    ),
                    SettingRow(icon: AppIcon(Lucide.userPlus, size: 18), label: _busy ? 'Asking…' : 'Send a friend request', disabled: _busy, onPress: _add),
                  ],
                ),
              if (b.requests.isNotEmpty) ...[
                SizedBox(height: t.space(6)),
                PaneSection(title: 'Asked you', children: [
                  for (final r in b.requests)
                    SettingRow(
                      icon: AppIcon(Lucide.userPlus, size: 18),
                      label: r.shown,
                      hint: Text(requestLine(r)),
                      onPress: () => showChoices(context, title: '${r.shown} wants to be friends.', choices: [
                        Choice('Accept', Lucide.check, () => acceptRequest(context, r, buddies: b)),
                        Choice('Decline', Lucide.x, () => b.decline(r), danger: true),
                      ]),
                    ),
                ]),
              ],
              if (b.friends.isNotEmpty) ...[
                SizedBox(height: t.space(6)),
                PaneSection(title: 'Friends', children: [
                  for (final f in b.friends)
                    SettingRow(
                      icon: AppIcon(Lucide.userRound, size: 18),
                      label: f.shown,
                      hint: Text(f.name.isEmpty ? (f.bio.isEmpty ? 'Friends' : f.bio) : '@${f.username}${f.bio.isEmpty ? '' : ' · ${f.bio}'}'),
                      pressIsMenu: true,
                      onPress: () => showChoices(context, title: f.shown, choices: [
                        Choice('Remove friend', Lucide.userX, () => b.remove(f), danger: true),
                      ]),
                    ),
                ]),
              ],
              if (b.asked.isNotEmpty) ...[
                SizedBox(height: t.space(6)),
                PaneSection(title: 'Waiting for them', children: [
                  for (final a in b.asked)
                    SettingRow(
                      icon: AppIcon(Lucide.clock, size: 18),
                      label: a.shown,
                      hint: const Tr('Asked'),
                      onPress: () => showChoices(context, title: 'Take back your request to @${a.username}?', choices: [
                        Choice('Take it back', Lucide.x, () => b.remove(a), danger: true),
                      ]),
                    ),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }
}


/// The pictures this person had before (Me.picturesPast), as faces in a row: a press makes one the picture again, and
/// the one it takes the place of joins them. A long press, or a press with the other button, forgets one.
/// The line under Username on the profile page: how people find you; and, where the app moved to a relay on which the
/// name you go by is someone else's (Me.nameTaken; GMFB-25), that you have none on this relay yet and still have yours
/// on the one you came from.
String usernameWords(String? username, {({String name, String relay})? taken}) {
  if (username != null) return 'People add you as @$username.';
  if (taken == null) return 'How people find you to add you as a friend. Nobody sees your number.';
  final u = Uri.tryParse(taken.relay);
  final host = u == null || u.host.isEmpty ? 'this relay' : u.host;
  return '@${taken.name} belongs to someone else on $host, so you have no username on this relay yet: choose one for it here. On the relay you came from you are still @${taken.name}.';
}

/// The badge shown beside your name, chosen on the profile page (Matt, 2026-11-25: "We're also missing the section in
/// the profile to be able to set the badge"): the badges you have, each with what it is for, the one shown ticked. It
/// was on the Souls page and the profile bubble's card only.
class BadgeSection extends StatelessWidget {
  const BadgeSection({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([Me.instance, SpecialBadges.instance]),
      builder: (context, _) {
        final badges = SpecialBadges.instance.of('', me: true);
        final shown = SpecialBadges.instance.shownOf('', me: true);
        return PaneSection(
          title: 'Badge',
          description: Text(badges.isEmpty
              ? 'You have no badges yet. One you are given shows beside your name.'
              : badges.length == 1
                  ? 'Shown beside your name, everywhere.'
                  : 'Choose the one shown beside your name, everywhere.'),
          children: [
            for (final b in badges)
              SettingRow(
                key: ValueKey('profile-badge-${b.id}'),
                icon: AppIcon(b.icon, size: 18),
                label: b.name,
                hint: Text(b.about),
                control: shown?.id == b.id ? AppIcon(Lucide.check, size: 18, color: t.color('app-ink')) : null,
                onPress: shown?.id == b.id ? null : () => unawaited(Me.instance.setShowcase(b.id).catchError((_) {})),
              ),
          ],
        );
      },
    );
  }
}

class PastPictures extends StatelessWidget {
  const PastPictures({super.key});

  /// Makes [kept] the picture again, as it was kept.
  static Future<void> use(BuildContext context, String kept) async {
    ProfilePicture? made;
    try {
      made = await profilePictureOf(base64Decode(kept));
    } catch (_) {}
    if (made == null) {
      if (context.mounted) toast(context, 'Couldn\'t use that picture.', tone: GlacierToastTone.danger);
      return;
    }
    // What friends are sent is made from it again; this person's own screens keep it as it was.
    Me.instance.setPicture(ProfilePicture(sharp: made.sharp, small: made.small, full: kept.length <= ProfilePictures.fullMost ? kept : made.full));
    Buddies.instance.shareProfile();
    if (context.mounted) toast(context, 'Your earlier picture is back. Your friends will see it.');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final past = Me.instance.picturesPast;
    const size = 44.0;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.space(2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Earlier pictures', style: pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink'))),
        Text('Press one to use it again. Press and hold one to forget it.', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
        SizedBox(height: t.space(2)),
        Wrap(spacing: t.space(2), runSpacing: t.space(2), children: [
          for (final (i, kept) in past.indexed)
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onSecondaryTapUp: (_) => _forget(context, kept),
              child: GlacierPressable(
                key: ValueKey('past-picture-$i'),
                onPressed: () => unawaited(use(context, kept)),
                onLongPress: () => _forget(context, kept),
                semanticLabel: 'Earlier picture ${i + 1}. Use it again',
                builder: (context, state) => GlacierFocusRing(
                  visible: state.focused,
                  offset: 2,
                  child: AnimatedScale(
                    scale: state.pressed ? 0.94 : (state.hovered ? 1.06 : 1),
                    duration: t.duration('glacier-duration-fast'),
                    curve: t.curve('glacier-ease-out'),
                    child: ProfileFace(name: '', picture: kept, size: size),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }

  static void _forget(BuildContext context, String kept) => showChoices(context, title: 'Forget this earlier picture?', choices: [
        Choice('Forget it', Lucide.trash2, () => Me.instance.forgetPast(kept), danger: true),
      ]);
}

/// The mark a mode shows on a face (PresenceDot), and Invisible's own: a grey disc, ringed in the page's colour as the
/// others are. It was a hollow grey ring (Matt, 2026-12-05: "remove the border from the offline indicator circle").
class ModeMark extends StatelessWidget {
  const ModeMark({super.key, required this.mode, this.size = 16});
  final String mode;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (mode == 'invisible') {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: t.color('app-ink-3'), border: Border.all(color: t.color('glacier-bg'), width: Avatar.dotEdge(size))),
      );
    }
    return PresenceDot(presence: InboxPresence(network: 'Uplink', online: mode == 'online', away: mode == 'away', busy: mode == 'busy'), size: size);
  }
}

/// What Settings › Profile says of this install's username on Monad ([Me.ownChain]).
String chainWords(String state) => switch (state) {
  'on' => 'Your username is on Monad, where anyone can check that it\'s yours.'.t,
  'waiting' => 'Your username goes on Monad once you\'ve held it for a week.'.t,
  'sending' => 'Putting your username on Monad…'.t,
  _ => 'Your username couldn\'t be put on Monad. Uplink tries again when it next connects.'.t,
};

/// Says so where Monad named another key for [name] than the relay did: the chain wins, and its key is the one the
/// friend request went to (lib/me/me.dart, _chainWins).
void chainWarning(BuildContext context, String name) {
  if (Me.instance.chainSaid(name)?.verdict != NameChainVerdict.differs) return;
  toast(context, 'Uplink\'s relay and Monad disagree about who @{name} is. Uplink uses the key on Monad.'.tf({'name': tidyHandle(name)}), tone: GlacierToastTone.warning);
}
