import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/plugins/pack/format.dart';
import 'package:ghost_messaging/plugins/registry.dart';
import 'package:uplink_plugin_kit/names.dart' as kit;

/// The plugin kit (packages/uplink_plugin_kit, since 2026-12-10) keeps two of the app's lists as data, so it needs
/// nothing of the app: the names of the plugins Uplink ships with, and the icons it carries. Held here to the app's own,
/// so a plugin added or an icon dropped is a change to the kit too.
void main() {
  test('the names no pack may take are every shipped plugin\'s and its sections\'', () {
    expect(kit.reservedPluginNames, {for (final p in shippedPlugins) ...[packFold(p.name), for (final s in p.sections) packFold(s.label)]});
  });

  test('the icons a pack may name are the Lucide icons the app carries', () {
    expect(kit.packIconNames, Lucide.all.keys.toSet());
  });
}
