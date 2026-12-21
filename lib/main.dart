import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'app/error_log.dart';
import 'app/l10n.dart';
import 'app/theme.dart';
import 'app/updater.dart';
import 'app/window_buttons.dart';
import 'core/audio/sounds.dart';
import 'core/prova_state.dart';
import 'features/explore/explore_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Die Einstellungen liegen nur hier, auf diesem Gerät.
  final support = (await getApplicationSupportDirectory()).path;
  ErrorLog.install(support);
  _registerFontLicenses();
  // Windows: maximiert, ohne Titelleiste (eigene Fensterknöpfe oben rechts).
  await prepareWindow();
  await _prepareShortScreens();
  final state = ProvaState(support);
  await state.load();
  Sounds.instance.enabled = state.settings.sound;
  state.addListener(() => Sounds.instance.enabled = state.settings.sound);
  // Nach einem Update: alte, beiseitegeschobene Programmdateien wegräumen.
  // Nach Updates gesucht wird nur auf Knopfdruck in den Einstellungen.
  Future<void>.delayed(const Duration(seconds: 5), Updater.cleanUp);
  runApp(ProvaApp(state: state));
}

/// Handy (kürzere Seite unter 600 Punkten): immer quer und ohne Systemleisten.
/// Das Griffbrett braucht die Breite, hochkant wären die Bünde zu schmal.
/// Tablets und Computer bleiben frei.
Future<void> _prepareShortScreens() async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
  final views = WidgetsBinding.instance.platformDispatcher.views;
  if (views.isEmpty) return;
  final view = views.first;
  if (view.physicalSize.shortestSide / view.devicePixelRatio >= 600) return;
  try {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  } catch (e, st) {
    ErrorLog.record(e, st, where: 'Querformat');
  }
}

void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in const [
      ('Sora', 'OFL-Sora.txt'),
      ('IBM Plex Sans', 'OFL-IBMPlexSans.txt'),
      ('Prova Signs (Bravura Text)', 'OFL-ProvaSigns.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString('assets/fonts/$file'));
    }
  });
}

class ProvaApp extends StatelessWidget {
  const ProvaApp({super.key, required this.state, this.home});
  final ProvaState state;

  /// Für Tests: anderer Startbildschirm.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return ProvaScope(
      state: state,
      child: ValueListenableBuilder(
        valueListenable: L10n.language,
        builder: (context, language, _) => ListenableBuilder(
          listenable: state,
          builder: (context, _) => MaterialApp(
            title: 'Prova',
            debugShowCheckedModeBanner: false,
            theme: buildProvaTheme(Palette.light),
            darkTheme: buildProvaTheme(Palette.dark),
            themeMode: state.settings.themeMode,
            locale: language.locale,
            supportedLocales: const [Locale('de', 'CH'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) =>
                _PaletteSwitch(child: WindowButtonsOverlay(child: child ?? const SizedBox.shrink())),
            home: home ?? const ExploreScreen(),
          ),
        ),
      ),
    );
  }
}

/// Setzt die Farben (`ProvaColors`) passend zu hell/dunkel. Ändert sich der
/// Modus, wird alles neu aufgebaut, auch Teile, die nicht vom Theme abhängen.
class _PaletteSwitch extends StatelessWidget {
  const _PaletteSwitch({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (ProvaColors.use(dark ? Palette.dark : Palette.light)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        void rebuild(Element e) {
          e.markNeedsBuild();
          e.visitChildren(rebuild);
        }

        (context as Element).visitChildren(rebuild);
      });
    }
    return child;
  }
}
