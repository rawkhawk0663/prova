import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'error_log.dart';

/// Lässt den Bildschirm des Handys an, solange die Band spielt oder Prova
/// zuhört. Wer Gitarre spielt, hat keine Hand frei zum Antippen.
class ScreenAwake {
  ScreenAwake._();
  static const _channel = MethodChannel('prova/bildschirm');
  static final _wanting = <Object>{};
  static bool _on = false;

  /// [who] braucht den Bildschirm (oder nicht mehr).
  static Future<void> set(Object who, bool wants) async {
    wants ? _wanting.add(who) : _wanting.remove(who);
    final on = _wanting.isNotEmpty;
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
