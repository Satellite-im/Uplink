/// What Ghost.md's editor tests drew the editor under, cut to what they read: the person's choices that dress the
/// page ([AppPreferences], Ghost.md's lib/core/preferences.dart), the store a test sets them in ([preferences]), the
/// stylesheets the token engine reads after the kit's own ([loadAppSheet], Ghost.md's lib/app/style_sheets.dart),
/// and the app's root ([GhostApp], Ghost.md's lib/app/ghost_app.dart): the tokens over everything with the page's
/// attributes, and the page's own type and ground.
///
/// Test-only stand-ins: the package draws a note in whatever host puts it on screen (Uplink), and has none of
/// Ghost.md's app. What was left out of the root: the interface size and the pace (no test of the editor sets
/// either), the shell's stamps, the icon packs (the icons are Uplink's, `uplink_icons`), an iPhone's keyboard bar,
/// the haptics switch and storage.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

// --- the preferences -----------------------------------------------------------------------------------------------

const Map<String, String> _presetScheme = {'dawn': 'light', 'boreal': 'dark', 'ember': 'dark', 'sakura': 'light', 'meadow': 'light', 'tide': 'dark', 'dusk': 'dark'};
const List<String> _typefaces = ['maple', 'fira', 'jetbrains', 'inter', 'noto', 'plex', 'atkinson', 'lora'];
const List<String> _interfaceFaces = ['inter', 'noto', 'plex', 'atkinson'];
const List<String> _codeThemesLight = ['pastel', 'ink', 'github', 'solarized'];
const List<String> _codeThemesDark = ['pastel', 'ink', 'one-dark', 'dracula', 'nord'];

/// The choices that dress the page, with Ghost.md's defaults (`Preferences`): the theme, the faces, the text size and
/// the colours of code, and the kit's own steps.
@immutable
class AppPreferences {
  const AppPreferences({
    this.theme = 'dark',
    this.accent = 'ink',
    this.density = 'comfortable',
    this.rounding = 'round',
    this.textSize = 'large',
    this.typeface = 'inter',
    this.noteFace = 'maple',
    this.code = 'pastel',
    this.calm = false,
  });

  static const AppPreferences defaults = AppPreferences();

  final String theme;
  final String accent;
  final String density;
  final String rounding;
  final String textSize;
  final String typeface;
  final String noteFace;
  final String code;
  final bool calm;

  String get codeLight => _codeThemesLight.contains(code) ? code : defaults.code;
  String get codeDark => _codeThemesDark.contains(code) ? code : defaults.code;

  /// The page's attributes for these choices, as `applyPreferences` stamps them on the root (`Preferences.attrs`).
  Map<String, String> get attrs {
    final scheme = _presetScheme[theme] ?? theme;
    final ui = _interfaceFaces.contains(typeface) ? typeface : defaults.typeface;
    final note = _typefaces.contains(noteFace) ? noteFace : defaults.noteFace;
    return {
      if (scheme != 'system') 'theme': scheme,
      if (_presetScheme.containsKey(theme)) 'theme-preset': theme,
      if (density != defaults.density) 'density': density,
      if (accent != 'ink') 'accent': accent,
      if (rounding != defaults.rounding) 'rounding': rounding,
      if (textSize != defaults.textSize) 'text-size': textSize,
      if (ui != defaults.typeface) 'font': ui,
      'note-font': note,
      'code-light': codeLight,
      'code-dark': codeDark,
      if (calm) 'calm': 'on',
    };
  }
}

/// The person's choices as the app draws them; a test sets its own before it draws.
class PreferencesStore extends ValueNotifier<AppPreferences> {
  PreferencesStore() : super(AppPreferences.defaults);

  /// Ghost.md's store read its device here; this one keeps nothing, and starts from the defaults.
  void startWithoutStorage() => value = AppPreferences.defaults;
}

final PreferencesStore preferences = PreferencesStore();

// --- the stylesheets -----------------------------------------------------------------------------------------------

/// Ghost.md's stylesheets, in the order its page loads them after the kit's tokens (test/assets/css, copied from
/// glyph's assets/css).
const List<String> appStyleSheets = ['test/assets/css/ink.css', 'test/assets/css/app.css', 'test/assets/css/typefaces.css'];

/// The kit's token sheet and [appStyleSheets] over it, read from the files: the package ships none of Ghost.md's
/// stylesheets as assets, and the kit's own is read where the package config says the kit is.
Future<TokenSheet> loadAppSheet() async {
  final config = File('.dart_tool/package_config.json');
  final packages = (jsonDecode(config.readAsStringSync()) as Map<String, dynamic>)['packages'] as List<dynamic>;
  final glacier = packages.cast<Map<String, dynamic>>().firstWhere((package) => package['name'] == 'glacier');
  var root = config.absolute.uri.resolve(glacier['rootUri'] as String).toFilePath();
  if (!root.endsWith('/')) root = '$root/';
  final kit = glacierTokensAsset.replaceFirst('packages/glacier/', '');
  return TokenSheet.parseAll([File('$root$kit').readAsStringSync(), for (final sheet in appStyleSheets) File(sheet).readAsStringSync()]);
}

// --- the app -------------------------------------------------------------------------------------------------------

/// Inter's other subsets, which the page reaches by unicode-range and Flutter by falling back.
const interFallbacks = [
  'Inter Variable LatinExt',
  'Inter Variable Cyrillic',
  'Inter Variable CyrillicExt',
  'Inter Variable Greek',
  'Inter Variable GreekExt',
  'Inter Variable Vietnamese',
];

/// The root a test draws one screen under: the design tokens with the page's attributes and [preferences]'
/// (`GhostApp`).
class GhostApp extends StatelessWidget {
  const GhostApp({super.key, required this.sheet, this.home = const SizedBox.shrink()});

  final TokenSheet sheet;
  final Widget home;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppPreferences>(
      valueListenable: preferences,
      builder: (context, prefs, _) => WidgetsApp(
        color: const Color(0xFF0D0D0D),
        debugShowCheckedModeBanner: false,
        pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) => PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
        builder: (context, child) => GlacierTheme(
          sheet: sheet,
          attrs: {
            'platform': defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS ? 'mobile' : 'desktop',
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) 'titlebar': 'overlay',
            'tabs': 'on',
            ...prefs.attrs,
          },
          typography: const GlacierTypography(
            features: [FontFeature('cv11'), FontFeature('ss01')],
            fallbacks: {
              'Inter Variable': interFallbacks,
              'Fira Code Variable': ['Fira Code Variable LatinExt', 'Fira Code Variable Symbols'],
              'Noto Sans Variable': ['Noto Sans Variable LatinExt'],
              'IBM Plex Sans': ['IBM Plex Sans LatinExt'],
            },
          ),
          child: BackdropGroup(child: HapticsProvider(enabled: _phone, child: _InkOverrides(child: _Page(child: GlacierToastProvider(child: child!))))),
        ),
        home: home,
      ),
    );
  }
}

/// Ghost.md's haptics switch as a device that has kept nothing has it: on a phone, where there is a motor.
bool get _phone => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

/// `html, body`: the paper, the ink, and the sans face with its features.
class _Page extends StatelessWidget {
  const _Page({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dark = t.isDark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: const Color(0x00000000),
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: ColoredBox(
        color: t.color('glacier-bg'),
        child: ScrollConfiguration(behavior: const _PageScroll(), child: DefaultTextStyle(style: t.text('md'), child: child)),
      ),
    );
  }
}

/// How Ghost.md's pages scroll (its lib/core/page_scroll.dart): an iPhone's rubber band, a list that stops elsewhere.
class _PageScroll extends ScrollBehavior {
  const _PageScroll();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => switch (getPlatform(context)) {
        TargetPlatform.iOS => const BouncingScrollPhysics(parent: RangeMaintainingScrollPhysics()),
        TargetPlatform.macOS => const BouncingScrollPhysics(decelerationRate: ScrollDecelerationRate.fast, parent: RangeMaintainingScrollPhysics()),
        _ => const ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics()),
      };
}

/// ink.css's rules that reach into the kit's parts, where no token does.
class _InkOverrides extends StatelessWidget {
  const _InkOverrides({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlacierOverrides(switchThumbColor: _paper, segmentedSelectedLabelColor: _paper, segmentedThumbShadow: _none, child: child);
  }

  static Color _paper(Tokens t) => t.color('app-paper');
  static List<BoxShadow> _none(Tokens t) => const [];
}
