// A circle member's roles on their profile card (GMFB-97), as lib/ui/profile_card.dart's profileRoles finds them: by
// the circle the card was opened from, and none where it was opened from no circle.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circle.dart';
import 'package:ghost_messaging/ui/profile_card.dart';

void main() {
  final leads = CircleRole.make('Leads', hue: 'rose');
  final readers = CircleRole.make('Readers', hue: 'amber');
  final base = CircleManifest(owner: 'a' * 64, version: 1, name: 'Book Club', hue: 'coral', icon: 'book', spaces: const []);
  final m = base.next(extra: base.withRoles(roles: [leads, readers], assignments: {'f2': [leads.id, readers.id], 'f3': [readers.id]}));
  final circle = Circle(seed: 'b' * 64, owner: 'a' * 64, manifest: m, mine: true);

  test('opened from a circle, their roles there, highest first', () {
    expect(profileRoles(ProfileSubject.ghost(id: 'f2', circle: circle), 'f2').map((r) => r.name), ['Leads', 'Readers']);
    expect(profileRoles(ProfileSubject.ghost(id: 'f3', circle: circle), 'f3').map((r) => r.name), ['Readers']);
  });

  test('someone with no role, or a card opened from no circle, has none', () {
    expect(profileRoles(ProfileSubject.ghost(id: 'f9', circle: circle), 'f9'), isEmpty);
    expect(profileRoles(const ProfileSubject.ghost(id: 'f2'), 'f2'), isEmpty);
  });
}
