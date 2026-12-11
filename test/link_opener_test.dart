import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/platform.dart';

// GMFB-111 (tintin, Windows 0.13.7): "when I press add the bot to your server it opens file explorer in documents
// folder". Windows opened links with explorer, which can't read an address with & or %20 in it.
void main() {
  test('on Windows a link goes to the shell\'s handler for addresses, whole; elsewhere to open or xdg-open', () {
    // A link with & and %20 in it, as the Discord bot's invite was.
    const invite = 'https://discord.com/oauth2/authorize?client_id=9&scope=bot%20applications.commands&permissions=1024';
    expect(invite, contains('&'));
    void opens(bool windows, bool mac, String exe, List<String> args) {
      final (e, a) = MacPlatform.linkOpener(invite, windows: windows, mac: mac);
      expect(e, exe);
      expect(a, args);
    }

    opens(true, false, 'rundll32', ['url.dll,FileProtocolHandler', invite]);
    opens(false, true, 'open', [invite]);
    opens(false, false, 'xdg-open', [invite]);
  });
}
