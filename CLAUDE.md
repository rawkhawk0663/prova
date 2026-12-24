# Prova – Hinweise für die Entwicklung

Prova zeigt Tonleitern in jeder Tonart auf dem Gitarrengriffbrett und erklärt, wie sie gebaut sind. Dazu gibt es Übungen, eine Begleitband und ein Mikrofon, das beim Spielen zuhört. Der Besitzer ist Gitarrenlehrer und programmiert nicht selbst. Erkläre Änderungen deshalb in einfacher Sprache und ohne Fachjargon.

Prova übernimmt nur die Grundidee von Frettle (Tonleitern auf dem Griffbrett). Frettle steht unter der AGPL: **keinen Code und keine Daten daraus übernehmen.**

Der Bauplan liegt als Artifact „Prova Bauplan“ beim Besitzer. Kurzfassung:
1. **Griffbrett und Tonleitern** (fertig): 33 Tonleitern in allen Tonarten, richtig geschrieben, Beschriftung Noten/Intervalle/Stufen, Lagen mit 4 Bünden, Anhören, Stimmungen, Kapodaster, Linkshänder.
2. **Lagen und Verstehen** (fertig): Lagen auf drei Arten (vier Bünde, Töne pro Saite, CAGED), Vergleich mit einer anderen Tonleiter, Akkorde der Tonleiter, „passt zu“. Siehe „Muster, Vergleich, Akkorde“.
3. **Üben** (fertig): Lücken füllen, Töne finden, Tonleiter erkennen, durch alle Tonarten. Fortschritt nur auf dem Gerät. Siehe „Üben“.
4. **Band** (fertig): Schlagzeug, Bass, Klavier passend zur Tonleiter, **alle fünf Stile** Rock, Funk, Swing, Bossa nova, Ballade (Entscheid des Besitzers). Klang in der App gerechnet, keine Aufnahmen. Erfundene Begleitungen, keine echten Lieder. Siehe „Band“.
5. **Zuhören** (fertig): Tonerkennung über das Mikrofon, Übung mit der echten Gitarre, Stimmgerät. Siehe „Zuhören“.
Bass und Ukulele kommen später, erst nach der Gitarre.

## Regeln (nie brechen)
- **Keine Daten verlassen das Gerät.** Kein Konto, kein Server, keine Analyse, keine Werbung, keine Käufe.
- **Internet nur für „Nach Updates suchen“** (Zahnrad → Über Prova), nur auf Knopfdruck.
- **Mikrofon** nur auf Wunsch und immer sichtbar (`MicSign`), nie aufnehmen, speichern oder verschicken. Es geht aus, sobald man die Ansicht verlässt oder Prova nicht mehr zu sehen ist.
- Keine persönlichen Daten und keine urheberrechtlich geschützten Inhalte im (öffentlichen) Projekt. Keystore und Schlüssel nie ins Projekt.
- Keine Hinweise auf andere Apps in Kommentaren, Texten und Doku.

## Sprache und Gestaltung
- Oberfläche Deutsch (Grundsprache, Schweizer Schreibweise: „ss“ statt „ß“) und Englisch (britisch). **Jeder sichtbare Text** als `tr('Deutsch', 'English')` (`lib/app/l10n.dart`). Kein `const` um Widgets mit `tr(...)`.
- Code-Kommentare deutsch, Bezeichner englisch. Dateinamen auf der Festplatte und JSON-Schlüssel nie übersetzen.
- Texte: Satz-Schreibweise, keine Grossbuchstaben-Labels, keine kleinen Überschriften über Überschriften. Einfache Sprache, Knöpfe mit aktiven Verben.
- **Farbe nur für Musik** (Zeichnung vom Besitzer genehmigt): `brand`/`rootDot` = Grundton (und Logo), `sun` = Unterschied beim Vergleich, `mint` = gewählter oder klingender Akkord, `teal` = klingt gerade, `wrong` = falsche Antwort. Alle Knöpfe, Umschalter und Auswahlen sind grau oder weiss, höchstens ein gefüllter Knopf (`solid`) pro Ansicht. Keine Karten um Griffbrett, Töne oder Abschnitte, viel Leerraum, eher klein als gross.
- Farben über `ProvaColors` (`lib/app/theme.dart`, dunkel und hell). Schriften Sora (Titel, 600) und Plex (Text).
- Bedienelemente aus `lib/widgets/controls.dart` (`Pressable` als Grundlage, `PickerText`, `ProvaButton`, `IconAction`, `Segments`, `TextTabs`, `LinkText`, `PageHeader`), keine Material-Knöpfe daneben. Auf dem Handy sind sie klein gezeichnet, die Trefferfläche ist 42 hoch.
- Vorzeichen ♭ ♯ ♮ 𝄫 𝄪: Sora und Plex haben sie nicht. Jeder Text, der sie zeigen kann, braucht `fontFamilyFallback: kSignsFallback` (Schrift `ProvaSigns`, Teilmenge aus Bravura Text, OFL, wegen des geschützten Namens umbenannt; 𝄪 und 𝄫 vergrössert, alle Zeichen mit etwas Abstand links und rechts).
- Handy (kürzere Seite unter 600): immer quer, Vollbild. `context.compact` (Höhe unter 520) für knappe Darstellung.
- Windows ohne Titelleiste, eigene graue Fensterknöpfe auf Höhe der Kopfzeile (`window_buttons.dart`). Kopfzeilen mit `WindowDragArea(doubleTapMaximizes: false)`, sonst warten Taps auf ein Doppeltippen.
- Kontextmenü mit Rechtsklick und langem Drücken (`widgets/context_menu.dart`).
- **Beschreibung** `README.md` (Deutsch) und `README.en.md` (Englisch), Bilder in `bilder/`. Bei jeder sichtbaren Änderung ungefragt nachführen („Kommt bald“ abhaken, neue Bilder).

## Musik (`lib/core/music/`)
- `Note(letter, alter)`: Stammton plus Vorzeichen (−2 bis +2). `above(steps, semitones)` schreibt einen Ton über einem anderen richtig (Terz bleibt Terz).
- `Interval(degree, semitones)`, Formeln wie `'1 b2 b3 b4 b5 b6 b7'`. `ScaleType` (`scales.dart`): 33 Tonleitern in Familien, Modi mit `parentId`/`mode` (Herkunft), `shortName` für die Kopfzeile. Neue Tonleitern hinten in ihrer Familie anhängen, `id` nie ändern (steht in den Einstellungen).
- `Scale(root, type)`: `notes` (geschrieben), `simplerRoot` (leichter lesbare gleich klingende Tonart, z. B. Fes → E), `parent`.
- Namen (`names.dart`): deutsch (H, B, Fis, Es, Heses, Eses, Asas) oder international. `LabelMode`: Noten, Intervalle, Stufen.
- Gitarre (`guitar.dart`): **Saite 1 = hohe Saite.** `Tuning`-Vorlagen und eigene Stimmung (Abstand pro Saite in Halbtönen zur Standardstimmung), Kapodaster bis 9, Bünde 12/15/19/22/24.
- Lagen (`hand_position.dart`): 4 Bünde ab `start`; in der ersten Lage gehören die leeren Saiten (bzw. der Kapo-Bund) dazu.

## Muster, Vergleich, Akkorde (Paket 2)
- **Muster** (`core/music/patterns.dart`, `PatternKind`, `BoardPattern`): `frets` (vier Bünde, `id` = Bund des Zeigefingers, aus `HandPosition`), `perString` (Töne pro Saite: 3 bei 7–9 Tönen, 2 bei Pentatonik/6 Tönen, 4 bei chromatisch; `id` = Stufe, mit der das Muster auf der tiefsten Saite beginnt; feste Stellen `cells`; Muster, die nicht aufs Griffbrett passen, fehlen und erscheinen in der Auswahl blass mit „braucht N Bünde“), `caged` (`id` 0–4 = C A G E D; Bünde-Bereiche für den Grundton C verschoben, bei Moll einen Bund höher; nach Lage geordnet; nur wenn alle Saiten gleich weit von der Standardstimmung weg sind, `tuningShift`). Der Kapodaster ist der Sattel.
- Einstellungen: `positionKind`, `positionStart` (vier Bünde), `patternId` (die anderen), `pattern` liefert das gültige Muster (`Patterns.pick`, nächstliegendes, wenn es das gewählte nicht mehr gibt). Pfeiltasten: `stepPosition` geht durch die Muster der Art, vor dem ersten kommt das ganze Griffbrett.
- **Abspielen**: ganzes Griffbrett = eine Oktave ab dem tiefsten Grundton; in einer Lage alle Töne der Lage von tief nach hoch und zurück.
- **Ansicht unter dem Griffbrett** (`BottomPanel`: Töne, Vergleichen, Akkorde, Band): am Computer Reiter rechts neben der Lage, auf dem Handy der Knopf unten links mit Menü. Was zur Ansicht gehört (womit verglichen wird, Drei-/Vierklänge), steht rechts neben der Tonreihe.
- **Vergleich** (`core/music/compare.dart`, `ScaleComparison`): gleicher Grundton, nach Klang. `changed` (gelb, `DotKind.changed`), `missing` (gestrichelt, `DotKind.missing`), Paare auf derselben Stufe („♭4 statt 4“). Vorschlag: die nächste bekannte Tonleiter (`familiar`), gewählte in `compareId`.
- **Akkorde** (`core/music/chords.dart`): Stufenakkorde nur bei 7 Tönen mit jeder Stufe einmal (`ScaleChords.available`), Terzen über die Tonleiter geschichtet; Namen aus den Halbtönen (`_names`), sonst Abstände in Klammern. Römische Zahl gross bei grosser Terz. Gewählter Akkord: Grundton mint (`chordRoot`), Töne mit Mint-Ring (`chord`), Rest blass; Anschlag `Sounds.strum` in enger Lage. „passt zu“ (`fitSuffix`) pro Tonleiter von Hand gepflegt.

## Üben (Paket 3)
- `core/practice/round.dart`: `PracticeRound` stellt Fragen (`GapQuestion`, `FindQuestion`, `NameQuestion`) aus den Einstellungen, gewichtet nach Unsicherheit; mit festem `Random` in Tests wiederholbar. Ganzes Griffbrett = jede Frage in einer anderen Lage mit vier Bünden. „Durch alle Tonarten“ = 12 Fragen im Quintenzirkel, Schreibweise mit den wenigsten Vorzeichen (`spell`).
- `core/practice/progress.dart`: `PracticeProgress`, Fächer 0–5 pro Übung, Tonleiter, Lage und Ton (`gaps|altered|frets:5|b4`) bzw. `name|dorian|hear`; ab 3 „sitzt“. Datei `fortschritt.json` (Format `prova-fortschritt` v1). Schlüssel nie ändern.
- `features/practice/`: `practice_home.dart` (Auswahl, Übungen, Fortschritt pro Lage), `practice_screen.dart` (eine Runde; richtig = geht von selbst weiter, aufgelöst oder falsch = auf Knopfdruck). Im Punkt steht immer das, wonach nicht gefragt wurde (gefragt ♭5, im Punkt Des).
- Einstellungen `practiceAllKeys`, `practiceAskNames`, `practiceHear`, `practiceAllScales`.

## Band (Paket 4)
- `core/band/progressions.dart`: Akkordfolgen pro Tonleiter von Hand, 4 oder 12 Takte, erste = typisch, letzte = nur der Grundakkord. `*` hinter einem Akkord (`away`) = die Tonleiter passt hier nicht (Auflösung), dann zeigt das Griffbrett nur Akkordtöne. Ein Test prüft, dass alle anderen Akkorde ganz in der Tonleiter liegen (ausser bei Pentatonik und Blues). `id` nie ändern.
- `groove.dart`: wer spielt was (Noten auf Schlägen) für fünf Stile, 4/4 und 3/4. `seed` macht jeden Durchgang ein wenig anders, in Tests wiederholbar.
- `instruments.dart`: Klänge gerechnet, keine Aufnahmen. `renderer.dart`: `BandWorker` mischt in einem eigenen Isolate drei Spuren (Schlagzeug, Bass, Klavier) als WAV.
- `band_player.dart`: rechnet ein Stück (meist 4 Takte) voraus und plant es auf die Uhr der Tonausgabe (`band_output.dart`, SoLoud `playScheduled`), nie über Timer. Änderungen über `sync(BandSpec)`, Wechsel auf dem nächsten Taktanfang. `moment` = was gerade zu hören ist. `onKey` = die Band ist in die nächste Tonart gewandert.
- `features/band/`: Fenster „Band einstellen“, Tempo, Schlagpunkte, Texte. Die Ansicht selbst steckt in `explore_screen.dart`.
- Die Band hört auf, wenn man übt, die Einstellungen öffnet, den Ton ausschaltet oder die App in den Hintergrund geht. Auf Android bleibt der Bildschirm an, solange sie spielt oder das Mikrofon an ist (`app/screen_awake.dart`, Kanal `prova/bildschirm` in `MainActivity.kt`).
- Tests ohne Lautsprecher mit `test/band_fakes.dart`. Mit echter Tonausgabe: `flutter test tool/band_live_test.dart`. Hörproben schreiben: `flutter test tool/band_demo_test.dart --dart-define=OUT=/pfad`.

## Zuhören (Paket 5)
- `core/audio/pitch_detector.dart`: Tonhöhe aus einem Stück Ton (YIN), 55 Hz bis über den 24. Bund, einstimmig. `note_tracker.dart` macht daraus gespielte Töne (stabil, Wiederanschlag zählt, Obertöne beim Ausklingen nicht). `tuner.dart`: welche Saite, wie weit daneben, ±4 Cent = stimmt.
- `core/audio/ear.dart`: `Ear.instance`, das einzige Mikrofon der App. `start(owner)`/`stop(owner)`: Nur wer es eingeschaltet hat, kann es ausschalten. Aufrufe laufen nacheinander. Solange Prova selbst etwas anschlägt (`Sounds.isRinging`), zählt nichts. `MicInput` ist die Naht für Tests (`test/listen_fakes.dart`). Paket `flutter_recorder` nur als Tonstrom, ohne Datei.
- `core/practice/play_run.dart`: Übung „Tonleiter spielen“ (`Exercise.play`, `features/practice/play_screen.dart`). Es wird immer die ganze Tonleiter verlangt: Fehlt ein Ton in den vier Bünden, liegt er einen Bund daneben (`PlayRun.near`). Eine andere Oktave ist kein Fehler. Fortschritt `play|…`, zählt nicht zum Balken der Lage. Einstellung `practiceByHeart`.
- `features/listen/`: Mikrofon-Zeichen und Hilfe (`mic_widgets.dart`), Stimmgerät (`tuner_screen.dart`). Mitspielen steckt in `explore_screen.dart`.
- Tests mit gerechneten Saiten (`test/guitar_sound.dart`). Messen: `flutter test tool/pitch_check_test.dart`. Mit echtem Mikrofon: `flutter test tool/mic_live_test.dart`. Unter Linux braucht der Test-Build `libasound2-dev`.

## Aufbau
- `lib/main.dart`: Start, Fenster, Lizenzen der Schriften.
- `lib/core/settings.dart`: `ProvaSettings` (Format `prova-einstellungen` v1) in `einstellungen.json` im Datenordner. `prova_state.dart`: `ProvaState` (Einstellungen und Fortschritt) + `ProvaScope`; `ProvaState.memory()` für Tests (ohne Datei und ohne Speichertimer).
- `lib/core/audio/sounds.dart`: gezupfte Saite (Karplus-Strong), `pluck` und `strum`, mit flutter_soloud.
- `lib/features/explore/`: Hauptbildschirm (`explore_screen.dart`: Titel mit Grundton und Tonleiter, darunter ein kurzer Satz, Griffbrett, Lage, Tonreihe, Abspielen, Tastenkürzel; `_desktop` und `_phone`), Teile davon (`explore_widgets.dart`), Auswahlen (`pickers.dart`), Texte zur Tonleiter (`scale_text.dart`).
- `lib/features/settings/`: Einstellungen und Updates.
- `lib/widgets/fretboard.dart`: `Fretboard` mit `BoardGeometry`: echte Bundabstände, Holz flach (`heightRatio`), auf schmalen Bildschirmen so weit angeglichen, dass kein Bund schmaler als `minFretWidth` wird; Linkshänder gespiegelt, Kapodaster, Lage-Fenster, Einlagen.
- `lib/app/`: Sprache, Farben, Fehlerprotokoll (`fehler.log`), Updater (GitHub-Releases, `rawkhawk0663/prova`), Version.

## Prüfen
```bash
export PATH=/home/user/sdk/flutter/bin:$PATH FLUTTER_ROOT=/home/user/sdk/flutter
flutter analyze
flutter test
flutter test tool/screens_test.dart --dart-define=SHOTS=/pfad/zum/ordner   # Bildschirmfotos mit echten Schriften
```
Nach sichtbaren Änderungen Bildschirmfotos ansehen (Desktop dunkel/hell, Handy quer 780×360, Einstellungen, Vergleich, Akkorde, Muster, Lage-Auswahl, Übungen, Band, Zuhören, Stimmgerät). Tests laufen mit den echten Schriften (`test/flutter_test_config.dart`).
Symbol neu erzeugen: `python3 tool/make_icon.py`.

## Bauen und Veröffentlichen
GitHub Actions (`.github/workflows/build.yml`) bauen bei jedem Push auf `main` Windows-ZIP, Setup (Inno Setup, `windows/installer/prova.iss`) und Android-APK und veröffentlichen sie als Release `v0.1.<Laufnummer>` (`--dart-define=PROVA_VERSION`). Die APK wird mit den Secrets `PROVA_KEYSTORE` (Base64) und `PROVA_KEYSTORE_PASSWORD` signiert; ohne sie fällt der Build auf den Debug-Schlüssel zurück, dann klappen Updates über Obtainium nicht.
