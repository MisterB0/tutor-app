import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/local_learning_store.dart';

/// The selectable colour themes. Every theme has a light and a dark variant;
/// the appearance setting decides which one is shown.
enum AppThemeId {
  sakura('Sakura', 'Sakura'),
  olive('Olive Green', 'Olive'),
  sea('Sea Blue', 'Sea'),
  rose('Rose', 'Rose'),
  sunset('Sunset', 'Sunset'),
  mocha('Mocha', 'Mocha'),
  oled('OLED', 'OLED'),
  custom('Custom', 'Custom');

  const AppThemeId(this.label, this.shortLabel);

  final String label;

  /// Short name shown on the preview tiles.
  final String shortLabel;
}

/// Whether the app follows the device or is forced to light/dark.
enum AppAppearance {
  system('System', Icons.brightness_auto_rounded),
  light('Light', Icons.light_mode_rounded),
  dark('Dark', Icons.dark_mode_rounded);

  const AppAppearance(this.label, this.icon);

  final String label;
  final IconData icon;

  ThemeMode get mode => switch (this) {
    AppAppearance.system => ThemeMode.system,
    AppAppearance.light => ThemeMode.light,
    AppAppearance.dark => ThemeMode.dark,
  };
}

/// Colours that the Material [ColorScheme] has no role for. Read them with
/// [ExpressiveColors.of].
@immutable
class ExpressiveColors extends ThemeExtension<ExpressiveColors> {
  const ExpressiveColors({
    required this.ink,
    required this.tile,
    required this.tileAlt,
    required this.cardBack,
    required this.cardBackText,
    required this.know,
    required this.onKnow,
    required this.knowContainer,
    required this.practice,
    required this.onPractice,
    required this.practiceContainer,
    required this.star,
    required this.accent,
  });

  /// Text and icons on tiles and soft surfaces.
  final Color ink;

  /// Soft surface for list tiles and cards.
  final Color tile;

  /// Stronger tonal surface (alternating tiles, highlights).
  final Color tileAlt;

  /// Back side of a flashcard and its text colour.
  final Color cardBack;
  final Color cardBackText;

  /// "Correct / known" colours: [know] is used for text, icons and solid
  /// buttons (with [onKnow] on top), [knowContainer] for tinted surfaces.
  final Color know;
  final Color onKnow;
  final Color knowContainer;

  /// "Wrong / practice" colours, same roles as above.
  final Color practice;
  final Color onPractice;
  final Color practiceContainer;

  /// Accent colour for earned lesson stars.
  final Color star;

  /// The theme's bright extra colour: found pairs and glows.
  final Color accent;

  /// Semantic aliases for success/error feedback:
  Color get success => know;
  Color get onSuccess => onKnow;
  Color get successContainer => knowContainer;
  Color get error => practice;
  Color get onError => onPractice;
  Color get errorContainer => practiceContainer;

  static ExpressiveColors of(BuildContext context) =>
      Theme.of(context).extension<ExpressiveColors>() ??
      AppThemes.expressiveFor(AppThemeId.sakura, Brightness.light);

  @override
  ExpressiveColors copyWith({
    Color? ink,
    Color? tile,
    Color? tileAlt,
    Color? cardBack,
    Color? cardBackText,
    Color? know,
    Color? onKnow,
    Color? knowContainer,
    Color? practice,
    Color? onPractice,
    Color? practiceContainer,
    Color? star,
    Color? accent,
  }) => ExpressiveColors(
    ink: ink ?? this.ink,
    tile: tile ?? this.tile,
    tileAlt: tileAlt ?? this.tileAlt,
    cardBack: cardBack ?? this.cardBack,
    cardBackText: cardBackText ?? this.cardBackText,
    know: know ?? this.know,
    onKnow: onKnow ?? this.onKnow,
    knowContainer: knowContainer ?? this.knowContainer,
    practice: practice ?? this.practice,
    onPractice: onPractice ?? this.onPractice,
    practiceContainer: practiceContainer ?? this.practiceContainer,
    star: star ?? this.star,
    accent: accent ?? this.accent,
  );

  @override
  ExpressiveColors lerp(ThemeExtension<ExpressiveColors>? other, double t) {
    if (other is! ExpressiveColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return ExpressiveColors(
      ink: mix(ink, other.ink),
      tile: mix(tile, other.tile),
      tileAlt: mix(tileAlt, other.tileAlt),
      cardBack: mix(cardBack, other.cardBack),
      cardBackText: mix(cardBackText, other.cardBackText),
      know: mix(know, other.know),
      onKnow: mix(onKnow, other.onKnow),
      knowContainer: mix(knowContainer, other.knowContainer),
      practice: mix(practice, other.practice),
      onPractice: mix(onPractice, other.onPractice),
      practiceContainer: mix(practiceContainer, other.practiceContainer),
      star: mix(star, other.star),
      accent: mix(accent, other.accent),
    );
  }
}

/// Raw colours of one theme variant.
class AppPalette {
  const AppPalette({
    required this.background,
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
    required this.ink,
    required this.tile,
    required this.tileAlt,
    required this.cardBack,
    required this.cardBackText,
    required this.accent,
  });

  /// A lighter, warmer partner of the theme colour, for gradients and light.
  final Color accent;

  final Color background;
  final Color primary;
  final Color onPrimary;
  final Color secondary;
  final Color onSecondary;
  final Color ink;
  final Color tile;
  final Color tileAlt;
  final Color cardBack;
  final Color cardBackText;
}

/// The four colours a learner picks for the custom theme.
@immutable
class CustomColors {
  const CustomColors({
    required this.background,
    required this.primary,
    required this.secondary,
    required this.text,
  });

  static const initial = CustomColors(
    background: Color(0xFFE8DEF8),
    primary: Color(0xFF6750A4),
    secondary: Color(0xFFC19AFF),
    text: Color(0xFF21005D),
  );

  final Color background;
  final Color primary;
  final Color secondary;
  final Color text;

  List<Color> get values => [background, primary, secondary, text];

  CustomColors withValue(int index, Color color) {
    final next = values..[index] = color;
    return CustomColors(
      background: next[0],
      primary: next[1],
      secondary: next[2],
      text: next[3],
    );
  }

  String encode() =>
      values.map((c) => c.toARGB32().toRadixString(16)).join(',');

  static CustomColors decode(String? stored) {
    final parts = [
      for (final part in (stored ?? '').split(','))
        ?int.tryParse(part, radix: 16),
    ];
    if (parts.length != 4) return initial;
    return CustomColors(
      background: Color(parts[0]),
      primary: Color(parts[1]),
      secondary: Color(parts[2]),
      text: Color(parts[3]),
    );
  }

  static double _contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  static Color _on(Color color) =>
      _contrast(color, Colors.white) >= _contrast(color, Colors.black)
      ? Colors.white
      : Colors.black;

  AppPalette get palette {
    // Unreadable text would also hide the way back, so it becomes black or white.
    final ink = _contrast(text, background) < 2 ? _on(background) : text;
    final onSecondary = _contrast(ink, secondary) < 3 ? _on(secondary) : ink;
    return AppPalette(
      background: background,
      primary: primary,
      onPrimary: _on(primary),
      secondary: secondary,
      onSecondary: onSecondary,
      ink: ink,
      tile: Color.lerp(background, ink, 0.06)!,
      tileAlt: Color.lerp(background, secondary, 0.4)!,
      cardBack: secondary,
      cardBackText: onSecondary,
      accent: secondary,
    );
  }
}

/// Builds the theme variants: every preset in light and dark, and the custom one.
abstract final class AppThemes {
  static const _sakuraLight = AppPalette(
    background: Color(0xFFE8DEF8),
    primary: Color(0xFF6750A4),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFFC19AFF),
    onSecondary: Color(0xFF21005D),
    ink: Color(0xFF21005D),
    tile: Color(0xFFF7F1FF),
    tileAlt: Color(0xFFD9C8F7),
    cardBack: Color(0xFFC19AFF),
    cardBackText: Color(0xFF21005D),
    accent: Color(0xFFFF9BD2),
  );
  static const _sakuraDark = AppPalette(
    background: Color(0xFF17131F),
    primary: Color(0xFFD0BCFF),
    onPrimary: Color(0xFF381E72),
    secondary: Color(0xFF4A3F6B),
    onSecondary: Color(0xFFEADDFF),
    ink: Color(0xFFEADDFF),
    tile: Color(0xFF262030),
    tileAlt: Color(0xFF3A3150),
    cardBack: Color(0xFF4F4272),
    cardBackText: Color(0xFFEADDFF),
    accent: Color(0xFFFF9BD2),
  );

  static const _oliveLight = AppPalette(
    background: Color(0xFFE3EDD8),
    primary: Color(0xFF2D4E2C),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFFB5D59B),
    onSecondary: Color(0xFF10260F),
    ink: Color(0xFF10260F),
    tile: Color(0xFFF0F6E9),
    tileAlt: Color(0xFFCBE0B8),
    cardBack: Color(0xFFB5D59B),
    cardBackText: Color(0xFF10260F),
    accent: Color(0xFFF2E37A),
  );
  static const _oliveDark = AppPalette(
    background: Color(0xFF121C12),
    primary: Color(0xFFA8D893),
    onPrimary: Color(0xFF0E2A0D),
    secondary: Color(0xFF2D4E2C),
    onSecondary: Color(0xFFD7ECC9),
    ink: Color(0xFFD7ECC9),
    tile: Color(0xFF1C2A1C),
    tileAlt: Color(0xFF2B3F2A),
    cardBack: Color(0xFF345A33),
    cardBackText: Color(0xFFD7ECC9),
    accent: Color(0xFFF2E37A),
  );

  static const _seaLight = AppPalette(
    background: Color(0xFFDEE3FF),
    primary: Color(0xFF3B47B2),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFF98A6FF),
    onSecondary: Color(0xFF0E1450),
    ink: Color(0xFF0E1450),
    tile: Color(0xFFEFF1FF),
    tileAlt: Color(0xFFC7CEFF),
    cardBack: Color(0xFF98A6FF),
    cardBackText: Color(0xFF0E1450),
    accent: Color(0xFF7FE3F5),
  );
  static const _seaDark = AppPalette(
    background: Color(0xFF111428),
    primary: Color(0xFFB4BDFF),
    onPrimary: Color(0xFF161E70),
    secondary: Color(0xFF343C8A),
    onSecondary: Color(0xFFDDE1FF),
    ink: Color(0xFFDDE1FF),
    tile: Color(0xFF1B2040),
    tileAlt: Color(0xFF2A316B),
    cardBack: Color(0xFF3A4396),
    cardBackText: Color(0xFFDDE1FF),
    accent: Color(0xFF7FE3F5),
  );

  static const _roseLight = AppPalette(
    background: Color(0xFFFCE4EC),
    primary: Color(0xFFA8325E),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFFFF9EBB),
    onSecondary: Color(0xFF3E0A1F),
    ink: Color(0xFF3E0A1F),
    tile: Color(0xFFFFF1F5),
    tileAlt: Color(0xFFF8C8D8),
    cardBack: Color(0xFFFF9EBB),
    cardBackText: Color(0xFF3E0A1F),
    accent: Color(0xFFFFC59E),
  );
  static const _roseDark = AppPalette(
    background: Color(0xFF1F1216),
    primary: Color(0xFFFFB1C8),
    onPrimary: Color(0xFF5E1133),
    secondary: Color(0xFF6B2F45),
    onSecondary: Color(0xFFFFD9E2),
    ink: Color(0xFFFFD9E2),
    tile: Color(0xFF2C1B21),
    tileAlt: Color(0xFF46262F),
    cardBack: Color(0xFF6B2F45),
    cardBackText: Color(0xFFFFD9E2),
    accent: Color(0xFFFFC59E),
  );

  static const _sunsetLight = AppPalette(
    background: Color(0xFFFFEBDD),
    primary: Color(0xFFA54B12),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFFFFB27A),
    onSecondary: Color(0xFF361200),
    ink: Color(0xFF361200),
    tile: Color(0xFFFFF5EE),
    tileAlt: Color(0xFFFAD2B8),
    cardBack: Color(0xFFFFB27A),
    cardBackText: Color(0xFF361200),
    accent: Color(0xFFFFE07A),
  );
  static const _sunsetDark = AppPalette(
    background: Color(0xFF1F150F),
    primary: Color(0xFFFFB68A),
    onPrimary: Color(0xFF532200),
    secondary: Color(0xFF6E3A1C),
    onSecondary: Color(0xFFFFDBC8),
    ink: Color(0xFFFFDBC8),
    tile: Color(0xFF2D2018),
    tileAlt: Color(0xFF482F21),
    cardBack: Color(0xFF6E3A1C),
    cardBackText: Color(0xFFFFDBC8),
    accent: Color(0xFFFFE07A),
  );

  static const _mochaLight = AppPalette(
    background: Color(0xFFF1E6DC),
    primary: Color(0xFF6F4E37),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFFCFAE92),
    onSecondary: Color(0xFF2A1A0F),
    ink: Color(0xFF2A1A0F),
    tile: Color(0xFFF9F3EE),
    tileAlt: Color(0xFFE2CFBE),
    cardBack: Color(0xFFCFAE92),
    cardBackText: Color(0xFF2A1A0F),
    accent: Color(0xFFFFB9A6),
  );
  static const _mochaDark = AppPalette(
    background: Color(0xFF1A1410),
    primary: Color(0xFFE3C3A8),
    onPrimary: Color(0xFF3F2A19),
    secondary: Color(0xFF5A4232),
    onSecondary: Color(0xFFF4DFCD),
    ink: Color(0xFFF4DFCD),
    tile: Color(0xFF271E18),
    tileAlt: Color(0xFF3D2F25),
    cardBack: Color(0xFF5A4232),
    cardBackText: Color(0xFFF4DFCD),
    accent: Color(0xFFFFB9A6),
  );

  /// Pure black, so OLED pixels stay off. The same in light and dark.
  static const _oled = AppPalette(
    background: Color(0xFF000000),
    primary: Color(0xFFD0BCFF),
    onPrimary: Color(0xFF381E72),
    secondary: Color(0xFF2E2647),
    onSecondary: Color(0xFFECE6F5),
    ink: Color(0xFFECE6F5),
    tile: Color(0xFF101010),
    tileAlt: Color(0xFF221C33),
    cardBack: Color(0xFF2E2647),
    cardBackText: Color(0xFFECE6F5),
    accent: Color(0xFFFF9BD2),
  );

  /// The learner's own colours, set by the [ThemeController].
  static CustomColors custom = CustomColors.initial;

  /// OLED and custom colours decide themselves whether they are dark.
  static Brightness brightnessOf(AppThemeId id, Brightness wanted) =>
      id != AppThemeId.oled && id != AppThemeId.custom
      ? wanted
      : ThemeData.estimateBrightnessForColor(palette(id, wanted).background);

  static AppPalette palette(AppThemeId id, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    switch (id) {
      case AppThemeId.sakura:
        return dark ? _sakuraDark : _sakuraLight;
      case AppThemeId.olive:
        return dark ? _oliveDark : _oliveLight;
      case AppThemeId.sea:
        return dark ? _seaDark : _seaLight;
      case AppThemeId.rose:
        return dark ? _roseDark : _roseLight;
      case AppThemeId.sunset:
        return dark ? _sunsetDark : _sunsetLight;
      case AppThemeId.mocha:
        return dark ? _mochaDark : _mochaLight;
      case AppThemeId.oled:
        return _oled;
      case AppThemeId.custom:
        return custom.palette;
    }
  }

  /// Parses a stored theme name, falling back to Light Sakura.
  static AppThemeId fromName(String? name) {
    for (final id in AppThemeId.values) {
      if (id.name == name) return id;
    }
    return AppThemeId.sakura;
  }

  /// Parses a stored appearance name, falling back to following the device.
  static AppAppearance appearanceFromName(String? name) {
    for (final appearance in AppAppearance.values) {
      if (appearance.name == name) return appearance;
    }
    return AppAppearance.system;
  }

  static ExpressiveColors expressiveFor(AppThemeId id, Brightness brightness) {
    final p = palette(id, brightness);
    final dark = brightnessOf(id, brightness) == Brightness.dark;
    return ExpressiveColors(
      ink: p.ink,
      tile: p.tile,
      tileAlt: p.tileAlt,
      cardBack: p.cardBack,
      cardBackText: p.cardBackText,
      know: dark ? const Color(0xFF8FD694) : const Color(0xFF1B5E20),
      onKnow: dark ? const Color(0xFF0B2E10) : const Color(0xFFFFFFFF),
      knowContainer: dark ? const Color(0xFF1E3A22) : const Color(0xFFCDEBCF),
      practice: dark ? const Color(0xFFF2B8B5) : const Color(0xFFB3261E),
      onPractice: dark ? const Color(0xFF601410) : const Color(0xFFFFFFFF),
      practiceContainer: dark
          ? const Color(0xFF4A1F1D)
          : const Color(0xFFF9DEDC),
      star: dark ? const Color(0xFFFFD24D) : const Color(0xFFE6A100),
      accent: p.accent,
    );
  }

  /// A pill that squares off while pressed, as in Material 3 Expressive.
  static const _morphing = ButtonStyle(
    shape: WidgetStateProperty<OutlinedBorder>.fromMap({
      WidgetState.pressed: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      WidgetState.any: StadiumBorder(),
    }),
  );

  static ThemeData build(AppThemeId id, Brightness wanted) {
    final brightness = brightnessOf(id, wanted);
    final p = palette(id, brightness);
    final dark = brightness == Brightness.dark;
    final muted = Color.lerp(p.ink, p.background, 0.28)!;
    final softest = dark
        ? Color.lerp(p.background, Colors.black, 0.18)!
        : Color.lerp(p.background, Colors.white, 0.72)!;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: p.primary,
          brightness: brightness,
        ).copyWith(
          primary: p.primary,
          onPrimary: p.onPrimary,
          primaryContainer: p.tileAlt,
          onPrimaryContainer: p.ink,
          secondary: p.secondary,
          onSecondary: p.onSecondary,
          secondaryContainer: p.tile,
          onSecondaryContainer: p.ink,
          surface: p.background,
          onSurface: p.ink,
          onSurfaceVariant: muted,
          surfaceContainerLowest: softest,
          surfaceContainerLow: p.tile,
          surfaceContainer: p.tile,
          surfaceContainerHigh: p.tile,
          surfaceContainerHighest: p.tileAlt,
          outline: Color.lerp(p.ink, p.background, 0.45)!,
          outlineVariant: Color.lerp(p.ink, p.background, 0.72)!,
          inverseSurface: dark ? p.tileAlt : p.ink,
          onInverseSurface: dark ? p.ink : p.background,
          error: dark ? const Color(0xFFFFB4AB) : const Color(0xFFD9273B),
        );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: p.background,
      canvasColor: p.background,
      colorScheme: scheme,
      extensions: [expressiveFor(id, brightness)],
      iconTheme: IconThemeData(color: p.ink),
      filledButtonTheme: const FilledButtonThemeData(style: _morphing),
      outlinedButtonTheme: const OutlinedButtonThemeData(style: _morphing),
      textButtonTheme: const TextButtonThemeData(style: _morphing),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        linearTrackColor: p.primary.withValues(alpha: 0.18),
        circularTrackColor: p.primary.withValues(alpha: 0.18),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: p.primary,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.primary,
        selectionColor: p.primary.withValues(alpha: 0.4),
        selectionHandleColor: p.primary,
      ),
    );
  }
}

/// Holds the selected theme and appearance, keeps both in the local database
/// and tells the app to rebuild when they change.
class ThemeController extends ChangeNotifier {
  ThemeController() {
    _rebuild();
  }

  AppThemeId _id = AppThemeId.sakura;
  AppAppearance _appearance = AppAppearance.system;
  late ThemeData _light;
  late ThemeData _dark;
  bool _themeTouched = false;
  bool _appearanceTouched = false;
  bool _disposed = false;

  static const String _settingKey = 'theme';
  static const String _appearanceKey = 'appearance';
  static const String _customKey = 'theme_custom';

  AppThemeId get id => _id;
  AppAppearance get appearance => _appearance;
  ThemeMode get mode => _appearance.mode;
  ThemeData get light => _light;
  ThemeData get dark => _dark;

  void _rebuild() {
    _light = AppThemes.build(_id, Brightness.light);
    _dark = AppThemes.build(_id, Brightness.dark);
  }

  /// Reads the saved theme and appearance. Safe to call before the first
  /// frame; the database is opened once and shared with the rest of the app.
  Future<void> load() async {
    try {
      final store = await LocalLearningStore.open();
      final settings = await store.getSettings(const [
        _settingKey,
        _appearanceKey,
        _customKey,
      ]);
      final savedTheme = settings[_settingKey];
      final savedAppearance = settings[_appearanceKey];
      var changed = false;
      if (!_themeTouched) {
        AppThemes.custom = CustomColors.decode(settings[_customKey]);
        final saved = AppThemes.fromName(savedTheme);
        if (saved != _id || saved == AppThemeId.custom) {
          _id = saved;
          _rebuild();
          changed = true;
        }
      }
      if (!_appearanceTouched) {
        final appearance = AppThemes.appearanceFromName(savedAppearance);
        if (appearance != _appearance) {
          _appearance = appearance;
          changed = true;
        }
      }
      if (changed && !_disposed) notifyListeners();
      unawaited(_syncIcon());
    } catch (_) {
      // Keep the defaults if storage is not available.
    }
  }

  Future<void> select(AppThemeId id) async {
    // Mark the choice as user-made even when it matches the current value, so
    // a late [load] cannot replace it with an older stored theme.
    _themeTouched = true;
    if (id == _id) return;
    _id = id;
    _rebuild();
    notifyListeners();
    unawaited(_syncIcon());
    try {
      final store = await LocalLearningStore.open();
      await store.setSetting(_settingKey, id.name);
    } catch (_) {
      // The theme still applies for this session.
    }
  }

  Future<void> setCustom(CustomColors colors) async {
    _themeTouched = true;
    AppThemes.custom = colors;
    _rebuild();
    notifyListeners();
    try {
      final store = await LocalLearningStore.open();
      await store.setSetting(_customKey, colors.encode());
    } catch (_) {
      // The colours still apply for this session.
    }
  }

  /// The launcher icon takes the theme's colour once the app is left.
  Future<void> _syncIcon() async {
    // Android cannot recolour an icon, so the custom theme keeps the last one.
    if (_id == AppThemeId.custom) return;
    try {
      await const MethodChannel(
        'app.tutor/app',
      ).invokeMethod('setIcon', _id.name);
    } catch (_) {
      // No launcher icon here (tests, desktop).
    }
  }

  Future<void> selectAppearance(AppAppearance appearance) async {
    _appearanceTouched = true;
    if (appearance == _appearance) return;
    _appearance = appearance;
    notifyListeners();
    try {
      final store = await LocalLearningStore.open();
      await store.setSetting(_appearanceKey, appearance.name);
    } catch (_) {
      // The setting still applies for this session.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Shorthand for the theme pieces used across the screens.
extension AppThemeContext on BuildContext {
  ColorScheme get scheme => Theme.of(this).colorScheme;
  ExpressiveColors get x => ExpressiveColors.of(this);
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
