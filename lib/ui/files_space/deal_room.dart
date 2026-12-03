/// A deal room in the app (Matt, 2026-12-03, "a private deal room"; lib/files/deal_link.dart): "Share as a link" on a
/// file or a folder of a Files space, which asks how long the link stays open, whether a viewer is asked who they are
/// (and has that drawn across every file), and whether downloads are offered; and "Shared links", the space's links
/// made on this device, each with who opened what, and Turn off, Turn on and Remove.
library;

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../files/deal_link.dart';
import '../../files/files_store.dart';
import '../../kit/settings_kit.dart';
import '../../kit/settings_type.dart';
import '../../me/me.dart';
import '../../net/hub_carrier.dart' show NetSigner;
import '../../sms.dart';
import '../../voice/voice.dart' show VoiceChannel;
import '../common.dart';
import '../../l10n/words.dart';

class _VaultOfThisInstall implements DealKeyVault {
  const _VaultOfThisInstall();
  static const name = 'deal_links';
  @override
  Future<String?> read() => Sms.instance.secretRead(name);
  @override
  Future<void> write(String value) => Sms.instance.secretKeep(name, value);
}

/// This install's links, their keys in its vault.
final DealRooms dealRooms = DealRooms(vault: const _VaultOfThisInstall());

/// How long a link stays open, in words.
String _lifeWords(DealLife life) => switch (life) {
      DealLife.day => 'A day'.t,
      DealLife.week => 'A week'.t,
      DealLife.month => 'A month'.t,
      DealLife.never => 'Until I turn it off'.t,
    };

String _when(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
}

/// Opens "Share as a link" for [files] of [c] ([title]: what the link is called at first, a folder's name or a file's).
void shareAsLink(BuildContext context, VoiceChannel c, List<SpaceFile> files, {required FilesStore store, required String title}) {
  if (files.isEmpty) return toast(context, 'There are no files here to share yet.'.t);
  unawaited(push<void>(context, (_) => DealShareScreen(channel: c, files: files, store: store, title: title)));
}

/// Opens the space's "Shared links".
void openDealLinks(BuildContext context, VoiceChannel c, {required FilesStore store}) => unawaited(push<void>(context, (_) => DealLinksScreen(channel: c, store: store)));

class DealShareScreen extends StatefulWidget {
  const DealShareScreen({super.key, required this.channel, required this.files, required this.store, required this.title, this.rooms});
  final VoiceChannel channel;
  final List<SpaceFile> files;
  final FilesStore store;
  final String title;

  /// The links' keeper: this install's where null (a test gives its own).
  final DealRooms? rooms;

  @override
  State<DealShareScreen> createState() => _DealShareScreenState();
}

class _DealShareScreenState extends State<DealShareScreen> {
  late final TextEditingController _title = TextEditingController(text: widget.title);
  DealLife _life = DealLife.week;
  bool _watermark = true, _downloads = false, _making = false;
  DealLink? _made;

  DealRooms get _rooms => widget.rooms ?? dealRooms;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    final access = widget.store.dealAccess(widget.channel);
    if (access == null) return toast(context, 'Not connected to the relay yet. Try again in a moment.'.t);
    setState(() => _making = true);
    try {
      final link = await _rooms.make(
        filesBase: access.base,
        space: access.space,
        token: access.token,
        signer: access.signer,
        life: _life,
        manifest: DealManifest(title: _title.text.trim().isEmpty ? widget.title : _title.text.trim(), from: Me.instance.displayName, files: widget.files, watermark: _watermark, downloads: _downloads),
      );
      await Clipboard.setData(ClipboardData(text: link.url));
      if (!mounted) return;
      setState(() => _made = link);
      toast(context, 'Link copied.'.t, tone: GlacierToastTone.success);
    } catch (e) {
      if (mounted) toast(context, '$e', tone: GlacierToastTone.danger);
    } finally {
      if (mounted) setState(() => _making = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget icon(LucideIcon i) => AppIcon(i, size: 18);
    final total = widget.files.fold<int>(0, (n, f) => n + f.size);
    final made = _made;
    return GhostPage(
      key: const ValueKey('deal-share'),
      title: 'Share as a link'.t,
      body: ListView(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
        children: [
          PaneBody(children: [
            PaneSection(
              title: 'What it shares',
              description: Text('${widget.files.length == 1 ? widget.files.single.name : '${widget.files.length} files'} · ${fileSize(total)}'),
              footer: const Tr('Anyone with the link can open these in a browser, with nothing to install. They are sealed end to end: the relay holding them can\'t read them, and the key is in the link itself.'),
              children: [
                SettingRowBox(child: GlacierInput(key: const ValueKey('deal-title'), controller: _title, ariaLabel: 'Title'.t, placeholder: 'Title'.t, size: GlacierFieldSize.md, disabled: made != null)),
              ],
            ),
            PaneSection(title: 'Open for', children: [
              for (final life in DealLife.values)
                SettingRow(
                  key: ValueKey('deal-life-${life.name}'),
                  label: _lifeWords(life),
                  disabled: made != null,
                  control: Pick(checked: _life == life, label: _lifeWords(life), disabled: made != null, onPress: () => setState(() => _life = life)),
                ),
            ]),
            PaneSection(title: 'Viewers', children: [
              SettingRow(
                key: const ValueKey('deal-watermark'),
                icon: icon(Lucide.shieldCheck),
                label: 'Ask who\'s viewing',
                hint: const Tr('Viewers give their name and email first. You see who opened what, and their name is drawn across every file.'),
                control: GlacierSwitch(checked: _watermark, disabled: made != null, ariaLabel: 'Ask who\'s viewing'.t, onCheckedChange: (v) => setState(() => _watermark = v)),
              ),
              SettingRow(
                key: const ValueKey('deal-downloads'),
                icon: icon(Lucide.download),
                label: 'Allow downloads',
                hint: const Tr('Off, the files can be read in the browser but aren\'t offered to save. Someone set on keeping a copy can still take a screenshot.'),
                control: GlacierSwitch(checked: _downloads, disabled: made != null, ariaLabel: 'Allow downloads'.t, onCheckedChange: (v) => setState(() => _downloads = v)),
              ),
            ]),
            if (made == null)
              PaneSection(children: [
                SettingRow(key: const ValueKey('deal-make'), icon: icon(Lucide.link), label: 'Make the link', disabled: _making, onPress: _make),
              ])
            else
              PaneSection(
                key: const ValueKey('deal-made'),
                title: 'Your link',
                footer: const Tr('It\'s copied. Paste it wherever you like. Shared links, in the space\'s files, shows who opened it and turns it off.'),
                children: [
                  SettingRowBox(child: Text(made.url, key: const ValueKey('deal-url'), style: pageText(t, t.fontSize('sm')))),
                  SettingRow(icon: icon(Lucide.copy), label: 'Copy the link', onPress: () async {
                    await Clipboard.setData(ClipboardData(text: made.url));
                    if (context.mounted) toast(context, 'Link copied.'.t, tone: GlacierToastTone.success);
                  }),
                  SettingRow(icon: icon(Lucide.users), label: 'Shared links', onPress: () => openDealLinks(context, widget.channel, store: widget.store)),
                ],
              ),
          ]),
        ],
      ),
    );
  }
}

/// The space's links made on this device, newest first.
class DealLinksScreen extends StatefulWidget {
  const DealLinksScreen({super.key, required this.channel, required this.store, this.rooms});
  final VoiceChannel channel;
  final FilesStore store;
  final DealRooms? rooms;

  @override
  State<DealLinksScreen> createState() => _DealLinksScreenState();
}

class _DealLinksScreenState extends State<DealLinksScreen> {
  DealRooms get _rooms => widget.rooms ?? dealRooms;
  String? _why;
  bool _reading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final access = widget.store.dealAccess(widget.channel);
    if (access == null) {
      setState(() {
        _reading = false;
        _why = 'Not connected to the relay yet.'.t;
      });
      return;
    }
    try {
      await _rooms.refresh(filesBase: access.base, signer: access.signer);
      _why = null;
    } catch (e) {
      _why = '$e';
    }
    if (mounted) setState(() => _reading = false);
  }

  String _state(DealLink l) {
    if (l.gone == 'revoked') return 'Off'.t;
    if (l.gone == 'expired') return 'Ran out'.t;
    return l.expires == null ? 'Open'.t : 'Open until {when}'.tf({'when': _when(l.expires!)});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: _rooms,
      builder: (context, _) {
        final links = _rooms.links ?? const <DealLink>[];
        return GhostPage(
          key: const ValueKey('deal-links'),
          title: 'Shared links'.t,
          body: ListView(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
            children: [
              PaneBody(children: [
                PaneSection(
                  footer: const Tr('Links made on this device. Each one opens its files in a browser until it runs out or you turn it off.'),
                  children: [
                    if (_reading && links.isEmpty)
                      SettingRowBox(child: const Tr('Looking up your links…'))
                    else if (_why != null)
                      SettingRowBox(child: Text(_why!))
                    else if (links.isEmpty)
                      SettingRowBox(child: const Tr('No links yet. Press and hold a file or a folder and choose Share as a link.'))
                    else
                      for (final l in links)
                        SettingRow(
                          key: ValueKey('deal-link-${l.id}'),
                          icon: AppIcon(l.open ? Lucide.link : Lucide.link2, size: 18),
                          label: l.title.isEmpty ? 'Shared files'.t : l.title,
                          hint: Text([
                            _state(l),
                            l.views == 1 ? '1 view'.t : '{n} views'.tf({'n': '${l.views}'}),
                          ].join(' · ')),
                          onPress: () => unawaited(push<void>(context, (_) => DealLinkScreen(channel: widget.channel, store: widget.store, link: l, rooms: _rooms))),
                        ),
                  ],
                ),
              ]),
            ],
          ),
        );
      },
    );
  }
}

/// One link: its address, who opened what, and Turn off or on, and Remove.
class DealLinkScreen extends StatefulWidget {
  const DealLinkScreen({super.key, required this.channel, required this.store, required this.link, this.rooms});
  final VoiceChannel channel;
  final FilesStore store;
  final DealLink link;
  final DealRooms? rooms;

  @override
  State<DealLinkScreen> createState() => _DealLinkScreenState();
}

class _DealLinkScreenState extends State<DealLinkScreen> {
  DealRooms get _rooms => widget.rooms ?? dealRooms;
  List<DealView>? _views;
  String? _why;
  bool _busy = false;

  DealLink get _link => _rooms.links?.where((l) => l.id == widget.link.id).firstOrNull ?? widget.link;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final access = widget.store.dealAccess(widget.channel);
    if (access == null) return;
    try {
      final v = await _rooms.views(_link, filesBase: access.base, signer: access.signer);
      if (mounted) setState(() => _views = v);
    } catch (e) {
      if (mounted) setState(() => _why = '$e');
    }
  }

  Future<void> _do(Future<void> Function(Uri base, NetSigner signer) what) async {
    final access = widget.store.dealAccess(widget.channel);
    if (access == null) return toast(context, 'Not connected to the relay yet. Try again in a moment.'.t);
    setState(() => _busy = true);
    try {
      await what(access.base, access.signer);
    } catch (e) {
      if (mounted) toast(context, '$e', tone: GlacierToastTone.danger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget icon(LucideIcon i) => AppIcon(i, size: 18);
    return ListenableBuilder(
      listenable: _rooms,
      builder: (context, _) {
        final l = _link;
        final views = _views;
        return GhostPage(
          key: ValueKey('deal-link-screen-${l.id}'),
          title: l.title.isEmpty ? 'Shared files'.t : l.title,
          body: ListView(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
            children: [
              PaneBody(children: [
                PaneSection(title: 'The link', children: [
                  SettingRowBox(child: Text(l.url, style: pageText(t, t.fontSize('sm')))),
                  SettingRow(icon: icon(Lucide.copy), label: 'Copy the link', onPress: () async {
                    await Clipboard.setData(ClipboardData(text: l.url));
                    if (context.mounted) toast(context, 'Link copied.'.t, tone: GlacierToastTone.success);
                  }),
                  SettingRow(icon: icon(Lucide.clock), label: 'Made', value: Text(_when(l.created))),
                  SettingRow(icon: icon(Lucide.fileText), label: 'Files', value: Text(l.files.length == 1 ? l.files.single.name : '${l.files.length}')),
                  SettingRow(icon: icon(Lucide.shieldCheck), label: 'Ask who\'s viewing', value: Text(l.watermark ? 'Yes'.t : 'No'.t)),
                  SettingRow(icon: icon(Lucide.download), label: 'Allow downloads', value: Text(l.downloads ? 'Yes'.t : 'No'.t)),
                ]),
                PaneSection(
                  key: const ValueKey('deal-views'),
                  title: 'Who opened it',
                  footer: l.watermark ? null : const Tr('This link doesn\'t ask viewers who they are, so each view says only when and in what browser.'),
                  children: [
                    if (_why != null)
                      SettingRowBox(child: Text(_why!))
                    else if (views == null)
                      SettingRowBox(child: const Tr('Looking…'))
                    else if (views.isEmpty)
                      SettingRowBox(child: const Tr('Nobody has opened it yet.'))
                    else
                      for (final v in views.take(200))
                        SettingRow(
                          icon: icon(v.file == null ? Lucide.eye : Lucide.fileText),
                          label: v.who,
                          hint: Text([
                            if (v.file != null && v.file! < l.files.length) 'Opened {file}'.tf({'file': l.files[v.file!].name}) else 'Opened the link'.t,
                            _when(v.at),
                            if (v.browser.isNotEmpty) v.browser,
                          ].join(' · ')),
                        ),
                  ],
                ),
                PaneSection(children: [
                  if (l.gone == null)
                    SettingRow(key: const ValueKey('deal-off'), icon: icon(Lucide.link2), label: 'Turn the link off', hint: const Tr('Nobody can open it until you turn it on again.'), disabled: _busy, onPress: () => _do((b, s) => _rooms.change(l, filesBase: b, signer: s, on: false)))
                  else if (l.gone == 'revoked')
                    SettingRow(key: const ValueKey('deal-on'), icon: icon(Lucide.link), label: 'Turn the link on', disabled: _busy, onPress: () => _do((b, s) => _rooms.change(l, filesBase: b, signer: s, on: true)))
                  else
                    SettingRow(key: const ValueKey('deal-renew'), icon: icon(Lucide.clock), label: 'Open it for another week', disabled: _busy, onPress: () => _do((b, s) => _rooms.change(l, filesBase: b, signer: s, life: DealLife.week))),
                  SettingRow(
                    key: const ValueKey('deal-remove'),
                    icon: icon(Lucide.trash2),
                    label: 'Remove the link',
                    disabled: _busy,
                    onPress: () => showChoices(context, title: 'Remove this link? It stops opening, and who opened it is forgotten. The files stay in the space.'.t, choices: [
                      Choice('Remove', Lucide.trash2, () => _do((b, s) async {
                            await _rooms.remove(l, filesBase: b, signer: s);
                            if (context.mounted) Navigator.of(context).maybePop();
                          }), danger: true),
                    ]),
                  ),
                ]),
              ]),
            ],
          ),
        );
      },
    );
  }
}
