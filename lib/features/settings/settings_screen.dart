import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/error_log.dart';
import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/version.dart';
import '../../core/music/guitar.dart';
import '../../core/music/names.dart';
import '../../core/prova_state.dart';
import '../../widgets/controls.dart';
import '../../widgets/visuals.dart';
import '../listen/tuner_screen.dart';
import 'update_section.dart';

/// Einstellungen: Gitarre, Namen, Darstellung, Tastenkürzel, Über Prova.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = ProvaScope.of(context);
    final s = state.settings;
    final compact = context.compact;
    final gap = SizedBox(height: compact ? 10 : 16);
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: context.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(title: tr('Einstellungen', 'Settings')),
                gap,
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: ListView(
                        children: [
                          _Section(
                            title: tr('Gitarre', 'Guitar'),
                            children: [
                              _Row(
                                title: tr('Stimmung', 'Tuning'),
                                detail: s.tuning.label(s.naming),
                                trailing: _TuningMenu(state: state),
                              ),
                              if (s.tuningId == Tuning.customId) _CustomTuning(state: state),
                              _Row(
                                title: tr('Stimmgerät', 'Tuner'),
                                detail: tr('Prova hört über das Mikrofon zu.', 'Prova listens through the microphone.'),
                                trailing: ProvaButton(
                                  label: tr('Gitarre stimmen', 'Tune the guitar'),
                                  onTap: () =>
                                      Navigator.of(context)
                                          .push(MaterialPageRoute<void>(builder: (_) => const TunerScreen())),
                                ),
                              ),
                              _Row(
                                title: tr('Kapodaster', 'Capo'),
                                detail: s.capo == 0
                                    ? tr('Ohne Kapodaster', 'No capo')
                                    : tr('Im ${s.capo}. Bund', 'At fret ${s.capo}'),
                                trailing: _Stepper(
                                  value: s.capo,
                                  min: 0,
                                  max: Guitar.maxCapo,
                                  onChanged: (v) => state.update((x) => x.capo = v),
                                ),
                              ),
                              _Row(
                                title: tr('Bünde', 'Frets'),
                                detail: tr('So viele Bünde zeigt das Griffbrett.', 'How many frets the neck shows.'),
                                trailing: Segments<int>(
                                  values: Guitar.fretChoices,
                                  labelOf: (f) => '$f',
                                  selected: s.frets,
                                  onChanged: (v) => state.update((x) => x.frets = v),
                                ),
                              ),
                              _SwitchRow(
                                title: tr('Für Linkshänder', 'Left-handed'),
                                detail: tr('Der Sattel liegt rechts.', 'The nut is on the right.'),
                                value: s.leftHanded,
                                onChanged: (v) => state.update((x) => x.leftHanded = v),
                              ),
                              _SwitchRow(
                                title: tr('Tiefe Saite oben', 'Low string on top'),
                                detail: tr(
                                  'Wie beim Blick von oben auf die Gitarre. Aus: wie in der Tabulatur.',
                                  'As seen when looking down at the guitar. Off: as in tablature.',
                                ),
                                value: s.lowStringOnTop,
                                onChanged: (v) => state.update((x) => x.lowStringOnTop = v),
                              ),
                            ],
                          ),
                          gap,
                          _Section(
                            title: tr('Namen und Klang', 'Names and sound'),
                            children: [
                              _Row(
                                title: tr('Notennamen', 'Note names'),
                                detail: s.naming == NoteNaming.german
                                    ? tr('H, B, Fis, Es wie im deutschen Sprachraum', 'H, B, Fis, Es as in German')
                                    : tr(
                                        'B, B♭, F♯, E♭ wie international üblich',
                                        'B, B♭, F♯, E♭ as used internationally',
                                      ),
                                trailing: Segments<NoteNaming>(
                                  values: NoteNaming.values,
                                  labelOf: (n) => n == NoteNaming.german ? tr('Deutsch', 'German') : 'International',
                                  selected: s.naming,
                                  onChanged: (v) => state.update((x) => x.naming = v),
                                ),
                              ),
                              _SwitchRow(
                                title: tr('Ton', 'Sound'),
                                detail: tr('Töne beim Antippen und Abspielen', 'Notes when tapping and playing'),
                                value: s.sound,
                                onChanged: (v) => state.update((x) => x.sound = v),
                              ),
                            ],
                          ),
                          gap,
                          _Section(
                            title: tr('Darstellung', 'Appearance'),
                            children: [
                              _Row(
                                title: tr('Farben', 'Colours'),
                                trailing: Segments<ThemeMode>(
                                  values: const [ThemeMode.dark, ThemeMode.light, ThemeMode.system],
                                  labelOf: (m) => switch (m) {
                                    ThemeMode.dark => tr('Dunkel', 'Dark'),
                                    ThemeMode.light => tr('Hell', 'Light'),
                                    ThemeMode.system => tr('Wie das Gerät', 'System'),
                                  },
                                  selected: s.themeMode,
                                  onChanged: (v) => state.update((x) => x.themeMode = v),
                                ),
                              ),
                              _Row(
                                title: tr('Sprache', 'Language'),
                                trailing: Segments<AppLanguage?>(
                                  values: const [...AppLanguage.values, null],
                                  labelOf: (l) => l?.label ?? tr('Wie das Gerät', 'System'),
                                  selected: s.language,
                                  onChanged: state.setLanguage,
                                ),
                              ),
                            ],
                          ),
                          if (!Platform.isAndroid && !Platform.isIOS) ...[gap, const _Shortcuts()],
                          gap,
                          const _About(),
                          gap,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: display(18, weight: FontWeight.w600)),
          const SizedBox(height: 4),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: ProvaColors.line),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Eine Zeile: links Titel und Erklärung, rechts die Bedienung. Bei wenig
/// Breite steht die Bedienung darunter.
class _Row extends StatelessWidget {
  const _Row({required this.title, this.detail, required this.trailing});
  final String title;
  final String? detail;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: body(15, weight: FontWeight.w600)),
        if (detail != null) Text(detail!, style: body(14, color: ProvaColors.muted)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text, const SizedBox(height: 8), trailing],
            );
          }
          return Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 16),
              trailing,
            ],
          );
        },
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.title, required this.detail, required this.value, required this.onChanged});
  final String title;
  final String detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: body(15, weight: FontWeight.w600)),
                  Text(detail, style: body(14, color: ProvaColors.muted)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// − Zahl + (Kapodaster, eigene Stimmung).
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.label,
    this.small = false,
  });
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  /// Statt der Zahl (z. B. der Name der Saite).
  final String? label;

  /// Kleiner (sechs nebeneinander).
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconAction(
          icon: Icons.remove_rounded,
          size: small ? 34 : 40,
          tooltip: tr('Weniger', 'Less'),
          bordered: true,
          onTap: value > min ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: small ? 38 : 54,
          child: Text(label ?? '$value', textAlign: TextAlign.center, style: display(18)),
        ),
        IconAction(
          icon: Icons.add_rounded,
          size: small ? 34 : 40,
          tooltip: tr('Mehr', 'More'),
          bordered: true,
          onTap: value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

class _TuningMenu extends StatelessWidget {
  const _TuningMenu({required this.state});
  final ProvaState state;

  @override
  Widget build(BuildContext context) {
    final s = state.settings;
    final ids = [for (final t in Tuning.presets) t.id, Tuning.customId];
    return DropdownButtonHideUnderline(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: ProvaColors.cardHigh,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: ProvaColors.line),
        ),
        child: DropdownButton<String>(
          value: ids.contains(s.tuningId) ? s.tuningId : 'standard',
          borderRadius: BorderRadius.circular(16),
          dropdownColor: ProvaColors.cardHigh,
          style: body(15.5, weight: FontWeight.w600),
          items: [
            for (final id in ids)
              DropdownMenuItem(
                value: id,
                child: Text(Tuning.byId(id, customOffsets: s.customOffsets).name),
              ),
          ],
          onChanged: (id) {
            if (id != null) state.update((x) => x.tuningId = id);
          },
        ),
      ),
    );
  }
}

/// Eigene Stimmung: jede Saite einzeln höher oder tiefer.
class _CustomTuning extends StatelessWidget {
  const _CustomTuning({required this.state});
  final ProvaState state;

  @override
  Widget build(BuildContext context) {
    final s = state.settings;
    final t = s.tuning;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, c) {
          // Alle sechs Saiten in einer Reihe, bei wenig Platz drei und drei.
          final perRow = c.maxWidth >= 6 * 112 ? 6 : 3;
          final w = c.maxWidth / perRow;
          return Wrap(
            runSpacing: 10,
            children: [
              for (var i = 5; i >= 0; i--)
                SizedBox(
                  width: w,
                  child: Column(
                    children: [
                      Text(tr('${i + 1}. Saite', 'String ${i + 1}'), style: body(13, color: ProvaColors.muted)),
                      _Stepper(
                        value: s.customOffsets[i],
                        min: -Tuning.customRange,
                        max: Tuning.customRange,
                        small: true,
                        label: noteName(t.strings[i].note, s.naming),
                        onChanged: (v) => state.update((x) => x.customOffsets = [...x.customOffsets]..[i] = v),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context) {
    final rows = [
      (
        'C D E F G A H',
        tr('Grundton wählen (B ist das H mit ♭)', 'Choose the root (H = B natural, B = B♭ in German names)'),
      ),
      ('#  −', tr('Grundton um einen Halbton höher oder tiefer schreiben', 'Raise or lower the root by a semitone')),
      ('← →', tr('Lage oder Muster wechseln', 'Change position or pattern')),
      (
        tr('Leertaste', 'Space'),
        tr('Tonleiter oder Band abspielen und anhalten', 'Play or stop the scale or the band'),
      ),
      ('↑ ↓', tr('Band schneller oder langsamer', 'Band faster or slower')),
      (tr('Ü', 'P'), tr('Üben', 'Practise')),
      ('M', tr('Mikrofon ein- und ausschalten', 'Switch the microphone on and off')),
      ('T', tr('Gitarre stimmen', 'Tune the guitar')),
      ('1  2  3', tr('Noten, Intervalle oder Stufen zeigen', 'Show notes, intervals or degrees')),
    ];
    return _Section(
      title: tr('Tastenkürzel', 'Keyboard shortcuts'),
      children: [
        for (final (keys, what) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                SizedBox(width: 150, child: Text(keys, style: display(15))),
                Expanded(child: Text(what, style: body(15))),
              ],
            ),
          ),
      ],
    );
  }
}

class _About extends StatelessWidget {
  const _About();

  Future<void> _showLog(BuildContext context) async {
    final text = await ErrorLog.read();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Fehlerprotokoll', 'Error log')),
        content: SizedBox(
          width: 640,
          height: 360,
          child: text.isEmpty
              ? Center(child: Text(tr('Keine Fehler aufgeschrieben.', 'No errors recorded.'), style: body(15)))
              : SingleChildScrollView(
                  child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                ),
        ),
        actions: [
          if (text.isNotEmpty)
            TextButton(
              onPressed: () async {
                await ErrorLog.clear();
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(tr('Protokoll leeren', 'Clear log')),
            ),
          if (text.isNotEmpty)
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: text)),
              child: Text(tr('Kopieren', 'Copy')),
            ),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Fertig', 'Done'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: tr('Über Prova', 'About Prova'),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              const ProvaLogo(size: 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Prova $provaVersion', style: display(17)),
                    Text(
                      tr(
                        'Tonleitern auf dem Griffbrett. Kein Konto, keine Daten, alles bleibt auf diesem Gerät. '
                            'Das Mikrofon ist nur an, wenn du es einschaltest. Prova hört zu, nimmt aber nichts auf.',
                        'Scales on the fretboard. No account, no data, everything stays on this device. '
                            'The microphone is only on when you switch it on. Prova listens but never records.',
                      ),
                      style: body(14, color: ProvaColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: UpdateSection()),
        if (Platform.isAndroid)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              tr(
                'Automatische Updates: In der App Obtainium „App hinzufügen“ wählen und die Adresse von Prova auf GitHub eintragen.',
                'Automatic updates: in the Obtainium app choose “Add app” and enter Prova’s GitHub address.',
              ),
              style: body(14, color: ProvaColors.muted),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    showLicensePage(context: context, applicationName: 'Prova', applicationVersion: provaVersion),
                icon: const Icon(Icons.description_outlined),
                label: Text(tr('Lizenzen ansehen', 'View licences')),
              ),
              OutlinedButton.icon(
                onPressed: () => _showLog(context),
                icon: const Icon(Icons.bug_report_outlined),
                label: Text(tr('Fehlerprotokoll ansehen', 'View error log')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
