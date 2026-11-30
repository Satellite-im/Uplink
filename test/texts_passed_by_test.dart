import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/onboarding/onboarding.dart';
import 'package:ghost_messaging/ui/circles/alpha_invite.dart';
import 'package:ghost_messaging/ui/settings_panes.dart' show appVersion;
import 'package:ghost_messaging/ui/whats_new.dart' show changelogSeenKey;

/// The app no longer opens on the page that asks to be the phone's texting app (Matt, 2026-11-29: "i don't want to
/// show the text messaging section in the onboarding"): a phone that can't send texts is marked as having passed them
/// by, and as a new install is, so its username comes next.
void main() {
  test('a new phone passes texts by and is marked as a new install: its username next, the alpha invite due, no old notes', () {
    final app = AppState();
    passTextsBy(app);
    expect(app.flag(textsSkippedKey, fallback: false), isTrue);
    expect(app.flag('onboarded', fallback: false), isTrue);
    expect(app.flag(accountDueKey, fallback: false), isTrue);
    expect(app.choice(alphaInviteKey, ''), alphaInviteDue);
    expect(app.choice(changelogSeenKey, ''), appVersion);
  });

  test('a phone set up before, whose texts stopped working, passes them by and is asked nothing a new install is', () {
    final app = AppState()
      ..setFlag('onboarded', true)
      ..set(changelogSeenKey, '0.12.60');
    passTextsBy(app);
    expect(app.flag(textsSkippedKey, fallback: false), isTrue);
    expect(app.flag(accountDueKey, fallback: false), isFalse);
    expect(app.choice(alphaInviteKey, ''), isEmpty);
    expect(app.choice(changelogSeenKey, ''), '0.12.60');
  });
}
