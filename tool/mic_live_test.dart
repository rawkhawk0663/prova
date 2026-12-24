// Prüft das Zuhören mit einem echten Tongerät: Prova spielt nichts, hört
// zwölf Sekunden zu und schreibt auf, welche Töne kamen. Braucht ein
// Mikrofon, darum nicht bei den normalen Tests.
//
//   flutter test tool/mic_live_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:prova/core/audio/ear.dart';
import 'package:prova/core/audio/note_tracker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Zuhören', () async {
    final ear = Ear();
    final me = Object();
    for (var round = 1; round <= 2; round++) {
      final tracker = NoteTracker(lowest: 40, highest: 79);
      final clock = Stopwatch()..start();
      final heard = <String>[];
      var count = 0;
      final sub = ear.readings.listen((r) {
        count++;
        final m = tracker.add(r);
        if (m != null) heard.add('$m@${clock.elapsedMilliseconds}');
      });
      expect(await ear.start(me), isTrue, reason: '${ear.problem}');
      await Future<void>.delayed(const Duration(seconds: 6));
      await ear.stop(me);
      await sub.cancel();
      // ignore: avoid_print
      print('Runde $round: $count Werte, Töne $heard');
    }
  });
}
