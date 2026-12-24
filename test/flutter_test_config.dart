import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests mit den echten Schriften: Nur so stimmt, ob alles auf den Bildschirm
/// passt (die Testschrift ist viel breiter).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (name, files) in const [
    ('Sora', ['Sora-SemiBold.ttf', 'Sora-Bold.ttf']),
    ('Plex', ['IBMPlexSans-Regular.ttf', 'IBMPlexSans-Medium.ttf', 'IBMPlexSans-SemiBold.ttf']),
    ('ProvaSigns', ['ProvaSigns.otf']),
  ]) {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
  await testMain();
}
