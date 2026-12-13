import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un lightstick guardado tras el primer emparejamiento exitoso.
///
/// Se identifica por su MAC (dirección Bluetooth), que no cambia
/// entre sesiones, y se muestra con el nombre personalizado que
/// puso el usuario en vez del nombre crudo del Bluetooth.
class SavedLightstick {
  const SavedLightstick({
    required this.mac,
    required this.customName,
    required this.lastConnected,
  });

  final String mac;
  final String customName;
  final DateTime lastConnected;

  SavedLightstick copyWith({String? customName, DateTime? lastConnected}) {
    return SavedLightstick(
      mac: mac,
      customName: customName ?? this.customName,
      lastConnected: lastConnected ?? this.lastConnected,
    );
  }

  Map<String, dynamic> toJson() => {
        'mac': mac,
        'customName': customName,
        'lastConnected': lastConnected.toIso8601String(),
      };

  factory SavedLightstick.fromJson(Map<String, dynamic> json) {
    return SavedLightstick(
      mac: json['mac'] as String,
      customName: json['customName'] as String,
      lastConnected:
          DateTime.tryParse(json['lastConnected'] as String? ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  /// "hace un momento", "hace 5 min", "hace 3 h", "hace 2 días"...
  String get lastConnectedRelative {
    final diff = DateTime.now().difference(lastConnected);
    if (diff.inMinutes < 1) return 'hace un momento';
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'hace ${diff.inHours} h';
    if (diff.inDays < 30) {
      return diff.inDays == 1 ? 'hace 1 día' : 'hace ${diff.inDays} días';
    }
    final d = lastConnected;
    return '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/${d.year}';
  }
}

/// Almacén local de lightsticks guardados (shared_preferences).
class SavedDevicesStore extends ChangeNotifier {
  static const String _key = 'saved_lightsticks_v1';

  List<SavedLightstick> _devices = [];
  List<SavedLightstick> get devices => List.unmodifiable(_devices);

  bool _loaded = false;
  bool get loaded => _loaded;

  SavedLightstick? byMac(String mac) {
    for (final d in _devices) {
      if (d.mac.toUpperCase() == mac.toUpperCase()) return d;
    }
    return null;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _devices = list
            .map((e) => SavedLightstick.fromJson(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => b.lastConnected.compareTo(a.lastConnected));
      } catch (_) {
        _devices = [];
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(_devices.map((d) => d.toJson()).toList()),
    );
    notifyListeners();
  }

  /// Guarda o actualiza un lightstick (nombre y última conexión).
  Future<void> upsert(SavedLightstick device) async {
    final i = _devices
        .indexWhere((d) => d.mac.toUpperCase() == device.mac.toUpperCase());
    if (i >= 0) {
      _devices[i] = device;
    } else {
      _devices.add(device);
    }
    _devices.sort((a, b) => b.lastConnected.compareTo(a.lastConnected));
    await _save();
  }

  /// Marca la última conexión de un guardado, si existe.
  Future<void> touch(String mac) async {
    final existing = byMac(mac);
    if (existing == null) return;
    await upsert(existing.copyWith(lastConnected: DateTime.now()));
  }

  Future<void> rename(String mac, String customName) async {
    final existing = byMac(mac);
    if (existing == null) return;
    await upsert(existing.copyWith(customName: customName));
  }

  /// Olvida un lightstick: deja de aparecer en "Mis lightsticks" y
  /// solo se podrá encontrar con el escaneo normal.
  Future<void> forget(String mac) async {
    _devices.removeWhere((d) => d.mac.toUpperCase() == mac.toUpperCase());
    await _save();
  }
}
