import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'error_log.dart';

/// Lässt den Bildschirm des Handys an, solange die Band spielt. Wer Gitarre
/// spielt, hat keine Hand frei zum Antippen.
class ScreenAwake {
  ScreenAwake._();
  static const _channel = MethodChannel('prova/bildschirm');
  static bool _on = false;

  static Future<void> set(bool on) async {
    if (on == _on || defaultTargetPlatform != TargetPlatform.android) return;
    _on = on;
    try {
      await _channel.invokeMethod<void>('anlassen', on);
    } on MissingPluginException {
      // Im Test gibt es keinen Bildschirm.
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Bildschirm anlassen');
    }
  }
}
