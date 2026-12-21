# Prova – Hinweise für die Entwicklung

Prova zeigt Tonleitern in jeder Tonart auf dem Gitarrengriffbrett und erklärt, wie sie gebaut sind. Später kommen Übungen und eine Begleitband dazu. Der Besitzer ist Gitarrenlehrer und programmiert nicht selbst. Erkläre Änderungen deshalb in einfacher Sprache und ohne Fachjargon.

Prova übernimmt nur die Grundidee von Frettle (Tonleitern auf dem Griffbrett). Frettle steht unter der AGPL: **keinen Code und keine Daten daraus übernehmen.**

Der Bauplan liegt als Artifact „Prova Bauplan“ beim Besitzer. Kurzfassung:
1. **Griffbrett und Tonleitern** (fertig): 33 Tonleitern in allen Tonarten, richtig geschrieben, Beschriftung Noten/Intervalle/Stufen, Lagen mit 4 Bünden, Anhören, Stimmungen, Kapodaster, Linkshänder.
2. **Lagen und Verstehen** (offen): Lagen umschaltbar als **3 Töne pro Saite und CAGED** (Entscheid des Besitzers: beides), Vergleich mit einer bekannten Tonleiter, Akkorde der Tonleiter.
3. **Üben** (offen): Lücken füllen, Intervalle finden, Tonleiter erkennen, durch alle Tonarten. Fortschritt nur auf dem Gerät.
4. **Band** (offen): Schlagzeug, Bass, Klavier passend zur Tonleiter, **alle fünf Stile** Rock, Funk, Swing, Bossa nova, Ballade (Entscheid des Besitzers). Klang in der App gerechnet, keine Aufnahmen. Erfundene Begleitungen, keine echten Lieder.
5. **Zuhören** (offen): Tonerkennung über das Mikrofon, Stimmgerät.
Bass und Ukulele kommen später, erst nach der Gitarre.

## Regeln (nie brechen)
- **Keine Daten verlassen das Gerät.** Kein Konto, kein Server, keine Analyse, keine Werbung, keine Käufe.
- **Internet nur für „Nach Updates suchen“** (Zahnrad → Über Prova), nur auf Knopfdruck.
- Mikrofon erst in Paket 5, nur sichtbar und nur auf Wunsch, nie aufnehmen oder speichern.
- Keine persönlichen Daten und keine urheberrechtlich geschützten Inhalte im (öffentlichen) Projekt. Keystore und Schlüssel nie ins Projekt.
- Keine Hinweise auf andere Apps in Kommentaren, Texten und Doku.

## Sprache und Gestaltung
- Oberfläche Deutsch (Grundsprache, Schweizer Schreibweise: „ss“ statt „ß“) und Englisch (britisch). **Jeder sichtbare Text** als `tr('Deutsch', 'English')` (`lib/app/l10n.dart`). Kein `const` um Widgets mit `tr(...)`.
- Code-Kommentare deutsch, Bezeichner englisch. Dateinamen auf der Festplatte und JSON-Schlüssel nie übersetzen.
- Texte: Satz-Schreibweise, keine Grossbuchstaben-Labels, keine kleinen Überschriften über Überschriften. Einfache Sprache, Knöpfe mit aktiven Verben.
- Farben über `ProvaColors` (`lib/app/theme.dart`, dunkel und hell), Verläufe `brand` (Pink→Violett, immer der Grundton), `mint`, `sun`, `sky`. Schriften Sora (Titel) und Plex (Text).
- Vorzeichen ♭ ♯ ♮ 𝄫 𝄪: Sora und Plex haben sie nicht. Jeder Text, der sie zeigen kann, braucht `fontFamilyFallback: kSignsFallback` (Schrift `ProvaSigns`, Teilmenge aus Bravura Text, OFL, wegen des geschützten Namens umbenannt; 𝄪 und 𝄫 vergrössert).
- Handy (kürzere Seite unter 600): immer quer, Vollbild. `context.compact` (Höhe unter 520) für knappe Darstellung.
- Windows ohne Titelleiste, eigene Fensterknöpfe (`window_buttons.dart`). Kopfzeilen mit `WindowDragArea(doubleTapMaximizes: false)`, sonst warten Taps auf ein Doppeltippen.
- Kontextmenü mit Rechtsklick und langem Drücken (`widgets/context_menu.dart`).
- **Beschreibung** `README.md` (Deutsch) und `README.en.md` (Englisch), Bilder in `bilder/`. Bei jeder sichtbaren Änderung ungefragt nachführen („Kommt bald“ abhaken, neue Bilder).

## Musik (`lib/core/music/`)
- `Note(letter, alter)`: Stammton plus Vorzeichen (−2 bis +2). `above(steps, semitones)` schreibt einen Ton über einem anderen richtig (Terz bleibt Terz).
- `Interval(degree, semitones)`, Formeln wie `'1 b2 b3 b4 b5 b6 b7'`. `ScaleType` (`scales.dart`): 33 Tonleitern in Familien, Modi mit `parentId`/`mode` (Herkunft), `shortName` für die Kopfzeile. Neue Tonleitern hinten in ihrer Familie anhängen, `id` nie ändern (steht in den Einstellungen).
- `Scale(root, type)`: `notes` (geschrieben), `simplerRoot` (leichter lesbare gleich klingende Tonart, z. B. Fes → E), `parent`.
- Namen (`names.dart`): deutsch (H, B, Fis, Es, Heses, Eses, Asas) oder international. `LabelMode`: Noten, Intervalle, Stufen.
- Gitarre (`guitar.dart`): **Saite 1 = hohe Saite.** `Tuning`-Vorlagen und eigene Stimmung (Abstand pro Saite in Halbtönen zur Standardstimmung), Kapodaster bis 9, Bünde 12/15/19/22/24.
- Lagen (`hand_position.dart`): 4 Bünde ab `start`; in der ersten Lage gehören die leeren Saiten (bzw. der Kapo-Bund) dazu.

## Aufbau
- `lib/main.dart`: Start, Fenster, Lizenzen der Schriften.
- `lib/core/settings.dart`: `ProvaSettings` (Format `prova-einstellungen` v1) in `einstellungen.json` im Datenordner. `prova_state.dart`: `ProvaState` + `ProvaScope`; `ProvaState.memory()` für Tests (ohne Datei und ohne Speichertimer).
- `lib/core/audio/sounds.dart`: gezupfte Saite (Karplus-Strong), `pluck` und `strum`, mit flutter_soloud.
- `lib/features/explore/`: Hauptbildschirm (`explore_screen.dart`: Kopfzeile mit Grundton/Tonleiter/Lage, Griffbrett, Tonleiste, Abspielen, Tastenkürzel), Auswahlen (`pickers.dart`), Texte zur Tonleiter (`scale_text.dart`).
- `lib/features/settings/`: Einstellungen und Updates.
- `lib/widgets/fretboard.dart`: `Fretboard` mit `BoardGeometry`, gleich breite Bünde, Linkshänder gespiegelt, Kapodaster, Lage-Fenster, Einlagen.
- `lib/app/`: Sprache, Farben, Fehlerprotokoll (`fehler.log`), Updater (GitHub-Releases, `rawkhawk0663/prova`), Version.

## Prüfen
```bash
export PATH=/home/user/sdk/flutter/bin:$PATH FLUTTER_ROOT=/home/user/sdk/flutter
flutter analyze
flutter test
flutter test tool/screens_test.dart --dart-define=SHOTS=/pfad/zum/ordner   # Bildschirmfotos mit echten Schriften
```
Nach sichtbaren Änderungen Bildschirmfotos ansehen (Desktop dunkel/hell, Handy quer 780×360, Einstellungen).
Symbol neu erzeugen: `python3 tool/make_icon.py`.

## Bauen und Veröffentlichen
GitHub Actions (`.github/workflows/build.yml`) bauen bei jedem Push auf `main` Windows-ZIP, Setup (Inno Setup, `windows/installer/prova.iss`) und Android-APK und veröffentlichen sie als Release `v0.1.<Laufnummer>` (`--dart-define=PROVA_VERSION`). Die APK wird mit den Secrets `PROVA_KEYSTORE` (Base64) und `PROVA_KEYSTORE_PASSWORD` signiert; ohne sie fällt der Build auf den Debug-Schlüssel zurück, dann klappen Updates über Obtainium nicht.
