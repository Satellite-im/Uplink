/// Settings › Claude (Matt, 2026-12-09: "also add a setting window for claude in settings when the plugin is enabled"):
/// shown while the Claude plugin is on. The chat itself is lib/claude/claude_network.dart.
///
/// - **On this computer**: whether Claude Code is here and signed in, whether tasks run here, the folder of the code,
///   the model, what one turn may spend, how many tasks at once, and what Claude may do (push, pull requests, merge,
///   release), each a switch. Kept on this computer alone.
/// - **On a phone or a browser**: where the tasks run (the computers heard working on them), since they never run here.
/// - **The chat**: how many tasks, what they have cost, and clearing it here.
library;

import 'dart:async';

import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../circles/claude.dart' show ClaudeError, ClaudeHost;
import '../claude/claude_dm.dart';
import '../claude/claude_network.dart';
import '../claude/claude_runner.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../platform_info.dart';
import 'files_space/folder_sync_entry.dart' show pickSyncFolder;
import 'common.dart';
import 'settings.dart';

Widget _icon(LucideIcon icon) => AppIcon(icon, size: 18);

/// The section, while the plugin is on.
List<SettingsSection> claudeSettingsSections() => [
      SettingsSection(
        id: 'claude',
        label: 'Claude',
        icon: _icon(Lucide.sparkles),
        hue: 'amber',
        group: 'app',
        when: (m) => ClaudeNetwork.on(m.app),
        summary: (_) {
          final n = ClaudeNetwork.instance;
          final open = n.dm.openTasks.length;
          if (open > 0) return open == 1 ? '1 task running'.t : '{n} tasks running'.tf({'n': '$open'});
          return ClaudeNetwork.canRun ? (n.setup.runHere ? 'Runs tasks on this computer'.t : 'Not running tasks here'.t) : 'Tasks run on your computer'.t;
        },
        page: (context, m) => const [ClaudeSettingsPane()],
      ),
    ];

/// Puts Settings › Claude in Settings, redrawn as the chat or the plugin's switch changes.
void addClaudeSettings() => SettingsSources.add(claudeSettingsSections, watch: [ClaudeNetwork.changes]);

class ClaudeSettingsPane extends StatefulWidget {
  const ClaudeSettingsPane({super.key});

  @override
  State<ClaudeSettingsPane> createState() => _ClaudeSettingsPaneState();
}

class _ClaudeSettingsPaneState extends State<ClaudeSettingsPane> {
  /// The end of the Anthropic API key kept here, once read; '' while reading; null where there is none.
  String? _key = '';

  @override
  void initState() {
    super.initState();
    if (ClaudeNetwork.canRun) unawaited(_readKey());
  }

  Future<void> _readKey() async {
    final k = await ClaudeNetwork.readKey();
    if (mounted) setState(() => _key = k == null ? null : ClaudeHost.endOf(k));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: ClaudeNetwork.instance, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final n = ClaudeNetwork.instance;
    final s = n.setup;
    final t = context.tokens;
    void set(ClaudeDeskSetup next) => n.setup = next;
    final tasks = n.dm.tasks;
    final cost = tasks.fold<double>(0, (a, x) => a + n.dm.stateOf(x.id).cost);
    final runners = {for (final x in tasks) n.dm.stateOf(x.id).runner}..remove('');
    final home = PlatformInfo.environment['HOME'] ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (ClaudeNetwork.canRun) ...[
        PaneSection(
          title: 'On this computer'.t,
          footer: Text(_key == null
              ? 'Claude works through the Anthropic API, paid for with your own key. Make one at console.anthropic.com › API keys and add it above; tasks written on any of your devices then run here.'.t
              : 'Each message you write in the Claude chat is a task. Claude works on it here, through the Anthropic API, in your code folder, in a git worktree of its own, so several tasks run at once. Reply in a task\'s thread to answer Claude or carry the task on.'.t),
          children: [
            SettingRow(
              key: const ValueKey('claude-api-key'),
              icon: _icon(Lucide.keyRound),
              label: 'Anthropic API key'.t,
              value: Text(_key == '' ? '…' : _key == null ? 'Add'.t : '…$_key', style: TextStyle(color: t.color(_key == null ? 'app-ink' : 'app-ink-3'))),
              onPress: () async {
                await push<void>(context, (_) => const ClaudeDeskKeyScreen());
                await _readKey();
              },
            ),
            SettingRow(
              key: const ValueKey('claude-run-here'),
              icon: _icon(Lucide.laptop),
              label: 'Run tasks on this computer'.t,
              control: GlacierSwitch(checked: s.runHere, onCheckedChange: (v) => set(s.copyWith(runHere: v)), ariaLabel: 'Run tasks on this computer'.t),
            ),
            SettingRow(
              key: const ValueKey('claude-folder'),
              icon: _icon(Lucide.folder),
              label: 'Code folder'.t,
              hint: Text(s.folderOr(home)),
              value: Text('Change'.t, style: TextStyle(color: t.color('app-ink'))),
              onPress: () async {
                final path = await pickSyncFolder('Claude', 'Choose the folder your code is in');
                if (path != null && path.isNotEmpty) set(s.copyWith(folder: path.endsWith('/') && path.length > 1 ? path.substring(0, path.length - 1) : path));
              },
            ),
          ],
        ),
        PaneSection(
          title: 'How it works'.t,
          children: [
            SettingRow(
              icon: _icon(Lucide.brain),
              label: 'Model'.t,
              layout: SettingRowLayout.stacked,
              control: GlacierSegmentedControl(
                fullWidth: true,
                value: s.model,
                onValueChange: (v) => set(s.copyWith(model: v)),
                options: const [GlacierSegmentedOption(value: 'fable', label: Text('Fable')), GlacierSegmentedOption(value: 'opus', label: Text('Opus')), GlacierSegmentedOption(value: 'sonnet', label: Text('Sonnet')), GlacierSegmentedOption(value: 'haiku', label: Text('Haiku'))],
              ),
            ),
            // How hard it thinks, where a task's box chose nothing else (lib/claude/claude_network.dart's pickers).
            SettingRow(
              icon: _icon(Lucide.gauge),
              label: 'Effort'.t,
              layout: SettingRowLayout.stacked,
              control: GlacierSegmentedControl(
                fullWidth: true,
                value: s.effort,
                onValueChange: (v) => set(s.copyWith(effort: v)),
                options: [for (final e in ClaudeDeskSetup.efforts) GlacierSegmentedOption(value: e, label: Text(ClaudeNetwork.effortShort(e)))],
              ),
            ),
            SettingRow(
              icon: _icon(Lucide.copy),
              label: 'Tasks at once'.t,
              layout: SettingRowLayout.stacked,
              control: GlacierSegmentedControl(
                fullWidth: true,
                value: '${s.most}',
                onValueChange: (v) => set(s.copyWith(most: int.parse(v))),
                options: [for (final x in ClaudeDeskSetup.mosts) GlacierSegmentedOption(value: '$x', label: Text('$x'))],
              ),
            ),
            SettingRow(
              icon: _icon(LucideMore.circleDollarSign),
              label: 'Most one reply may spend'.t,
              layout: SettingRowLayout.stacked,
              control: GlacierSegmentedControl(
                fullWidth: true,
                value: s.budget.toStringAsFixed(0),
                onValueChange: (v) => set(s.copyWith(budget: double.parse(v))),
                options: [for (final x in ClaudeDeskSetup.budgets) GlacierSegmentedOption(value: x.toStringAsFixed(0), label: Text('\$${x.toStringAsFixed(0)}'))],
              ),
            ),
          ],
        ),
        PaneSection(
          title: 'What Claude may do'.t,
          footer: Text('Claude always reads and changes the code in your folder, runs commands there and commits. Turn off what it should leave to you.'.t),
          children: [
            SettingRow(icon: _icon(Lucide.arrowUp), label: 'Push'.t, control: GlacierSwitch(checked: s.push, onCheckedChange: (v) => set(s.copyWith(push: v)), ariaLabel: 'Push'.t)),
            SettingRow(icon: _icon(Lucide.gitBranch), label: 'Open pull requests'.t, control: GlacierSwitch(checked: s.prs, onCheckedChange: (v) => set(s.copyWith(prs: v)), ariaLabel: 'Open pull requests'.t)),
            SettingRow(icon: _icon(Lucide.link2), label: 'Merge pull requests'.t, control: GlacierSwitch(checked: s.merge, onCheckedChange: (v) => set(s.copyWith(merge: v)), ariaLabel: 'Merge pull requests'.t)),
            SettingRow(icon: _icon(LucideMore.rocket), label: 'Release'.t, control: GlacierSwitch(checked: s.release, onCheckedChange: (v) => set(s.copyWith(release: v)), ariaLabel: 'Release'.t)),
          ],
        ),
      ] else
        PaneSection(
          title: 'Where tasks run'.t,
          footer: Text('Tasks run on a computer of yours with Uplink open, an Anthropic API key added in its Settings › Claude, and Run tasks on this computer on. Write them here; the answers come back to every device.'.t),
          children: [
            SettingRow(
              icon: _icon(Lucide.laptop),
              label: 'Computers'.t,
              value: Text(runners.isEmpty ? 'None heard yet'.t : runners.join(', '), style: TextStyle(color: t.color('app-ink-3'))),
            ),
          ],
        ),
      PaneSection(
        title: 'The chat'.t,
        children: [
          SettingRow(
            icon: _icon(Lucide.listChecks),
            label: 'Tasks'.t,
            value: Text('{n} · \${cost}'.tf({'n': '${tasks.length}', 'cost': cost.toStringAsFixed(2)}), style: TextStyle(color: t.color('app-ink-3'))),
          ),
          SettingRow(
            key: const ValueKey('claude-clear'),
            icon: _icon(Lucide.trash2),
            label: 'Clear the chat on this device'.t,
            onPress: tasks.isEmpty ? null : n.dm.clear,
          ),
        ],
      ),
    ]);
  }
}

/// The task's state in a word, for a screen reader and the list.
String claudeStatusWords(ClaudeTaskStatus s) => switch (s) {
      ClaudeTaskStatus.waiting => 'Waiting for a computer'.t,
      ClaudeTaskStatus.running => 'Working'.t,
      ClaudeTaskStatus.asking => 'Waiting for your answer'.t,
      ClaudeTaskStatus.done => 'Done'.t,
      ClaudeTaskStatus.failed => 'Failed'.t,
      ClaudeTaskStatus.stopped => 'Stopped'.t,
    };

/// The page the computer's Anthropic API key is given on (Matt, 2026-12-09: "Is there a spot to enter your anthropic
/// API key?"). Anthropic is asked whether the key is good before it is kept, in this computer's keychain.
class ClaudeDeskKeyScreen extends StatefulWidget {
  const ClaudeDeskKeyScreen({super.key});

  @override
  State<ClaudeDeskKeyScreen> createState() => _ClaudeDeskKeyScreenState();
}

class _ClaudeDeskKeyScreenState extends State<ClaudeDeskKeyScreen> {
  final _key = TextEditingController();
  bool _busy = false;
  String? _problem;
  String? _kept;

  @override
  void initState() {
    super.initState();
    unawaited(ClaudeNetwork.readKey().then((k) {
      if (mounted) setState(() => _kept = k == null ? null : ClaudeHost.endOf(k));
    }));
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final key = _key.text.trim();
    if (_busy || key.isEmpty) return;
    if (!ClaudeHost.looksLikeKey(key)) {
      setState(() => _problem = 'That doesn\'t look like an Anthropic API key. One starts with sk-ant-; copy it from console.anthropic.com › API keys.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? why;
    try {
      await ClaudeNetwork.instance.keepKey(key);
    } on ClaudeError catch (e) {
      why = e.words;
    } catch (_) {
      why = 'The key couldn\'t be kept in this computer\'s keychain.'.t;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = why;
    });
    if (why != null) return;
    _key.clear();
    toast(context, 'Claude works from this computer with this key.'.t);
    Navigator.of(context).maybePop();
  }

  Future<void> _forget() async {
    await ClaudeNetwork.instance.keepKey('');
    if (mounted) setState(() => _kept = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pad = EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom);
    return GhostPage(
      title: 'Anthropic API key',
      body: SettingsPaneScope(
        finder: SettingsFinder(),
        child: ListView(padding: pad, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
          SettingsCallout(
            icon: _icon(Lucide.info),
            child: Text('The key stays on this computer, in its keychain. Every task Claude works on here is paid for with it, so give it a spending limit in Anthropic\'s console.'.t),
          ),
          SizedBox(height: t.space(4)),
          PaneSection(
            title: 'The key',
            description: const Tr('At console.anthropic.com, open API keys, make a key for Uplink, and copy it.'),
            children: [
              SettingRowBox(
                child: GlacierInput(
                  key: const ValueKey('claude-desk-key-field'),
                  controller: _key,
                  type: GlacierInputType.password,
                  placeholder: 'sk-ant-…'.t,
                  ariaLabel: 'Anthropic API key',
                  autoCorrect: false,
                  autoCapitalize: TextCapitalization.none,
                  size: GlacierFieldSize.md,
                  onChange: (_) => setState(() {}),
                  onSubmitted: (_) => _save(),
                ),
              ),
              SettingRow(
                key: const ValueKey('claude-desk-key-save'),
                icon: _icon(Lucide.check),
                label: _busy ? 'Asking Anthropic…'.t : 'Keep this key'.t,
                disabled: _busy || _key.text.trim().isEmpty,
                onPress: _save,
              ),
            ],
          ),
          if (_kept != null)
            PaneSection(children: [
              SettingRow(
                key: const ValueKey('claude-desk-key-forget'),
                icon: _icon(Lucide.trash2),
                label: 'Forget the key ending {end}'.tf({'end': _kept!}),
                onPress: _forget,
              ),
            ]),
          if (_problem != null)
            Padding(
              padding: EdgeInsets.only(top: t.space(3)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: EdgeInsetsDirectional.only(end: t.space(2), top: 2), child: AppIcon(Lucide.triangleAlert, size: 16, color: t.danger)),
                Expanded(child: Text(_problem!, key: const ValueKey('claude-desk-key-problem'), style: pageText(t, t.fontSize('sm'), color: t.danger, height: 1.4))),
              ]),
            ),
        ]),
      ),
    );
  }
}
