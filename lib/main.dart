import 'dart:async';

import 'dart:ui' show PlatformDispatcher;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_shell.dart';
import 'data/local_learning_store.dart';
import 'l10n/app_localizations.dart';
import 'l10n/language_controller.dart';
import 'theme/app_theme.dart';
import 'util/app_log.dart';
import 'util/safe_media_query.dart';
import 'util/startup_trace.dart';

/// Set with `--dart-define=TUTOR_FRAME_LOG=true` to print frames that miss the
/// 60 Hz budget. Off (and tree-shaken) in normal builds.
const bool _logFrameTimings = bool.fromEnvironment('TUTOR_FRAME_LOG');

void main() {
  StartupTrace.mark('main()');
  WidgetsFlutterBinding.ensureInitialized();
  // Before Android 15 an app has to ask for the room behind the system bars.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLog.add(
      'Flutter error: ${details.exceptionAsString()}\n${details.stack}',
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.add('Dart error: $error\n$stack');
    return false;
  };
  if (_logFrameTimings) {
    SchedulerBinding.instance.addTimingsCallback((timings) {
      for (final timing in timings) {
        if (timing.totalSpan.inMilliseconds < 16) continue;
        // ignore: avoid_print
        print(
          '[frame] total=${timing.totalSpan.inMilliseconds}ms '
          'build=${timing.buildDuration.inMilliseconds}ms '
          'raster=${timing.rasterDuration.inMilliseconds}ms',
        );
      }
    });
  }
  // Open SQLite while the engine is still starting up. The shell and the theme
  // controller reuse this future, so the database is usually ready by the time
  // the first screen asks for settings.
  unawaited(
    LocalLearningStore.open()
        .then<void>((_) => StartupTrace.mark('store warmed'))
        .catchError((Object error) {
          debugPrint('[startup] store warm-up failed: $error');
        }),
  );
  runApp(const TutorApp());
}

class TutorApp extends StatefulWidget {
  const TutorApp({this.themeController, this.languageController, super.key});

  /// Lets tests supply their own controller.
  final ThemeController? themeController;
  final LanguageController? languageController;

  @override
  State<TutorApp> createState() => _TutorAppState();
}

class _TutorAppState extends State<TutorApp> {
  late final ThemeController _themeController =
      widget.themeController ?? ThemeController();
  late final LanguageController _languageController =
      widget.languageController ?? LanguageController();
  late final Listenable _settings = Listenable.merge([
    _themeController,
    _languageController,
  ]);

  @override
  void initState() {
    super.initState();
    // Starts loading the saved theme right away; the UI paints with the
    // default theme until it arrives and then switches smoothly.
    _themeController.load();
    _languageController.load();
  }

  @override
  void dispose() {
    if (widget.themeController == null) _themeController.dispose();
    if (widget.languageController == null) _languageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => MaterialApp(
        title: 'Tutor',
        debugShowCheckedModeBanner: false,
        theme: _themeController.light,
        darkTheme: _themeController.dark,
        themeMode: _themeController.mode,
        locale: _languageController.locale,
        supportedLocales: AppLanguage.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          // ignore: deprecated_member_use
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          // ignore: deprecated_member_use
          GlobalCupertinoLocalizations.delegate,
        ],
        localeResolutionCallback: (locale, _) =>
            AppLanguage.resolve(locale ?? const Locale('en')).locale,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          final dark = Theme.of(context).brightness == Brightness.dark;
          return MediaQuery(
            // Android occasionally reports NaN insets on the first warm-up
            // frame; sanitising them here keeps SafeArea and the shell finite.
            data: sanitizeMediaQuery(media),
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: dark
                    ? Brightness.light
                    : Brightness.dark,
                statusBarBrightness: dark ? Brightness.dark : Brightness.light,
                systemNavigationBarColor: Colors.transparent,
                // Otherwise Android puts its own veil behind the buttons.
                systemNavigationBarContrastEnforced: false,
                systemNavigationBarIconBrightness: dark
                    ? Brightness.light
                    : Brightness.dark,
              ),
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
        home: TutorShell(
          themeController: _themeController,
          languageController: _languageController,
        ),
      ),
    );
  }
}
