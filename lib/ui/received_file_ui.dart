/// Opening a file somebody sent in a network's chat (Matt, 2026-12-12: "Fix now, release 0.13.63"): in the app that
/// reads it, or, for one that would run something, its folder and a word on why.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/lucide.g.dart';
import '../files/file_kinds.dart' show FileKind;
import '../files/file_platform.dart';
import '../files/files_model.dart' show SpaceFile;
import '../files/received_file.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import 'common.dart';

/// Opens the file at [path], sent as [name]. A program, a script or the like ([programEndingOf], [programInside]) is not opened: anyone
/// who can write to the person could have sent it. It can be shown in its folder, saved or shared.
Future<void> openReceivedFile(BuildContext context, String path, String? name, {bool mine = false}) async {
  final shown = (name ?? '').trim().isEmpty ? path.split(RegExp(r'[/\\]')).last : name!.trim();
  // Marked here as well as when it came: one fetched before 0.13.63 has no mark.
  if (!mine) await markFromInternet(path);
  if (!context.mounted) return;
  final ending = programEndingOf(path, shown);
  if (ending == null && !programInside(path)) {
    await FilePlatform.open(path, shown);
    return;
  }
  final t = context.tokens;
  await showChoices(
    context,
    title: shown,
    header: Padding(
      padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
      child: Text(ending == null ? 'This file is a program, so it isn\'t opened from here. Open it yourself only if you trust whoever sent it.'.t : 'A {ending} file can run a program, so it isn\'t opened from here. Open it yourself only if you trust whoever sent it.'.tf({'ending': '.$ending'}), style: pageText(t, t.fontSize('md'), height: 1.4, color: t.color('app-ink-2'))),
    ),
    choices: [
      if (FilePlatform.canReveal) Choice(FilePlatform.revealWord, Lucide.folderOpen, () => unawaited(FilePlatform.reveal(path))),
      if (FilePlatform.canSave)
        Choice(FilePlatform.canShare ? 'Save' : 'Download', Lucide.download, () async {
          final said = await FilePlatform.save(path, SpaceFile.cleanName(shown), FileKind.mimeOf(shown));
          if (said != null && context.mounted) toast(context, said);
        }),
      if (FilePlatform.canShare) Choice('Share', Lucide.share2, () => unawaited(FilePlatform.share(path, shown, FileKind.mimeOf(shown)))),
    ],
  );
}
