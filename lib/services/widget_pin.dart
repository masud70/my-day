import 'dart:io';

import 'package:flutter/services.dart';

/// Whether the app can add a widget to the home screen for the person.
enum PinState {
  ok,

  /// MIUI (Xiaomi, Redmi, POCO) blocks it until "Home screen shortcuts" is
  /// allowed in the app's permissions.
  blocked,

  /// The launcher can't add widgets for apps.
  unsupported,
}

/// "Add to home screen" for widget designs (MainActivity.kt).
class WidgetPin {
  static const _channel = MethodChannel('app.myday/pin');

  static Future<PinState> state() async {
    if (!Platform.isAndroid) return PinState.unsupported;
    try {
      final s = await _channel.invokeMethod<String>('state');
      return PinState.values.firstWhere((v) => v.name == s, orElse: () => PinState.unsupported);
    } catch (_) {
      return PinState.unsupported;
    }
  }

  static Future<bool> request(String provider) async {
    try {
      return await _channel.invokeMethod<bool>('request', {'provider': provider}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openPermissions() => _channel.invokeMethod('openPermissions');
}
