// Keeps the phone safe while a film is being made: pauses when the battery
// is too warm (or Android itself says the phone is getting hot), when the
// battery is low, or (if chosen) when the charger is unplugged.
import 'dart:async';

import 'package:flutter/services.dart';

class DeviceStatus {
  final double temp; // battery temperature in °C (-100 if unknown)
  final int level; // battery % (-1 if unknown)
  final bool charging;
  final int thermal; // Android thermal status: 0 none .. 6 shutdown, -1 unknown
  const DeviceStatus(this.temp, this.level, this.charging, this.thermal);
  static const unknown = DeviceStatus(-100, -1, false, -1);
}

class DeviceGuard {
  static const _ch = MethodChannel('golden/device');

  double maxTemp; // pause above this battery temperature
  int minBattery; // pause below this charge (when not charging)
  bool onlyWhileCharging;
  final void Function(String? why) onPause; // null = running again
  bool Function() cancelled;

  DeviceGuard({
    this.maxTemp = 40,
    this.minBattery = 20,
    this.onlyWhileCharging = false,
    required this.onPause,
    required this.cancelled,
  });

  static Future<DeviceStatus> status() async {
    try {
      final m = await _ch.invokeMapMethod<String, Object?>('status');
      if (m == null) return DeviceStatus.unknown;
      return DeviceStatus(
        (m['temp'] as num?)?.toDouble() ?? -100,
        (m['level'] as num?)?.toInt() ?? -1,
        m['charging'] == true,
        (m['thermal'] as num?)?.toInt() ?? -1,
      );
    } catch (_) {
      return DeviceStatus.unknown;
    }
  }

  static Future<void> keepAwake(bool on) async {
    try {
      await _ch.invokeMethod('keepAwake', on);
    } catch (_) {}
  }

  /// Starts the background helper (ongoing notification + phone stays awake).
  static Future<void> workStart(String text) async {
    try {
      await _ch.invokeMethod('workStart', {'title': 'Golden Seed', 'text': text});
    } catch (_) {}
  }

  static DateTime _lastUpdate = DateTime(2000);
  static Future<void> workUpdate(String text, double? fraction) async {
    final now = DateTime.now();
    if (now.difference(_lastUpdate).inMilliseconds < 2000) return;
    _lastUpdate = now;
    try {
      await _ch.invokeMethod('workUpdate', {
        'title': 'Golden Seed',
        'text': text,
        'progress': fraction == null ? -1 : (fraction * 100).round().clamp(0, 100),
      });
    } catch (_) {}
  }

  static Future<void> workStop() async {
    try {
      await _ch.invokeMethod('workStop');
    } catch (_) {}
  }

  String? _reason(DeviceStatus s, {required bool resuming}) {
    // Resume only after cooling 3 °C below the limit, so it doesn't flicker.
    final limit = resuming ? maxTemp - 3 : maxTemp;
    if (s.temp > -50 && s.temp >= limit) {
      return 'Phone is warm (${s.temp.toStringAsFixed(1)} °C). Cooling down…';
    }
    // Android's own warning: 2 = moderate, 3 = severe.
    if (s.thermal >= (resuming ? 1 : 2)) return 'Android says the phone is getting hot. Cooling down…';
    if (onlyWhileCharging && !s.charging) return 'Waiting for the charger to be plugged in…';
    if (!s.charging && s.level >= 0 && s.level < (resuming ? minBattery + 2 : minBattery)) {
      return 'Battery is low (${s.level}%). Plug in the charger to continue…';
    }
    return null;
  }

  /// Called by the film maker every second of video. Waits while unsafe.
  Future<void> check() async {
    var s = await status();
    var why = _reason(s, resuming: false);
    if (why == null) return;
    onPause(why);
    while (why != null) {
      if (cancelled()) return;
      await Future<void>.delayed(const Duration(seconds: 10));
      s = await status();
      why = _reason(s, resuming: true);
      if (why != null) onPause(why);
    }
    onPause(null);
  }
}
