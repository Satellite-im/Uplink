import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_seen.dart';

/// The timer that slows or stops while the app is out of sight (lib/app_seen.dart PacedTimer; Matt, 2026-11-29:
/// "Uplink is using 2x more battery than reddit, are there any obvious performance improvements we can make?").
void main() {
  tearDown(() => AppSeen.set(true));

  test('it keeps one pace on the screen and a slower one away, and catches up at once when the app comes back', () {
    fakeAsync((clock) {
      var n = 0;
      final t = PacedTimer(const Duration(seconds: 20), const Duration(minutes: 3), () => n++);
      clock.elapse(const Duration(seconds: 60));
      expect(n, 3);
      AppSeen.set(false);
      clock.elapse(const Duration(minutes: 3, seconds: 1));
      expect(n, 4, reason: 'once in three minutes away, where it was nine times');
      AppSeen.set(true);
      expect(n, 5, reason: 'at once on coming back');
      clock.elapse(const Duration(seconds: 20));
      expect(n, 6);
      t.cancel();
      clock.elapse(const Duration(minutes: 10));
      AppSeen.set(false);
      AppSeen.set(true);
      expect(n, 6, reason: 'cancelled: nothing more, whatever the app does');
    });
  });

  test('with no pace for away it stops there altogether', () {
    fakeAsync((clock) {
      var n = 0;
      final t = PacedTimer(const Duration(seconds: 4), null, () => n++);
      AppSeen.set(false);
      expect(t.isActive, isFalse);
      clock.elapse(const Duration(hours: 1));
      expect(n, 0);
      AppSeen.set(true);
      expect(n, 1);
      expect(t.isActive, isTrue);
      t.cancel();
    });
  });
}
