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
    this.pin1,
    this.pin2,
  });

  final String mac;
  final String customName;
  final DateTime lastConnected;

  /// PIN del handshake AD, recordado por MAC. Solo sirve para
  /// confirmar directo si el stick reporta ese mismo PIN no-cero
  /// en el B7 (caso oficial); si el stick reporta 00 00, el PIN
  /// recordado se invalida y toca verificación de color. Nulo en
  /// guardados viejos o si aún no se conoce.
  final int? pin1;
  final int? pin2;

  bool get hasPin => pin1 != null && pin2 != null && (pin1 != 0 || pin2 != 0);

  SavedLightstick copyWith({
    String? customName,
    DateTime? lastConnected,
    int? pin1,
    int? pin2,
  }) {
    return SavedLightstick(
      mac: mac,
      customName: customName ?? this.customName,
      lastConnected: lastConnected ?? this.lastConnected,
      pin1: pin1 ?? this.pin1,
      pin2: pin2 ?? this.pin2,
    );
  }

  Map<String, dynamic> toJson() => {
        'mac': mac,
        'customName': customName,
        'lastConnected': lastConnected.toIso8601String(),
        if (pin1 != null) 'pin1': pin1,
        if (pin2 != null) 'pin2': pin2,
      };

  factory SavedLightstick.fromJson(Map<String, dynamic> json) {
    return SavedLightstick(
      mac: json['mac'] as String,
      customName: json['customName'] as String,
      lastConnected:
          DateTime.tryParse(json['lastConnected'] as String? ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0),
      // Compatibilidad hacia atrás: guardados sin PIN dan nulo.
      pin1: (json['pin1'] as num?)?.toInt(),
      pin2: (json['pin2'] as num?)?.toInt(),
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

  /// Recuerda el PIN del handshake para un guardado existente. Si
  /// el lightstick aún no está guardado no crea entrada: el PIN
  /// viaja en el diálogo de guardar (ver main.dart).
  Future<void> savePin(String mac, int pin1, int pin2) async {
    final existing = byMac(mac);
    if (existing == null) return;
    if (existing.pin1 == pin1 && existing.pin2 == pin2) return;
    await upsert(existing.copyWith(pin1: pin1, pin2: pin2));
  }

  /// Borra el PIN recordado de un guardado (el stick reportó
  /// PIN 00 00 o la sesión no quedó autorizada).
  Future<void> clearPin(String mac) async {
    final existing = byMac(mac);
    if (existing == null || !existing.hasPin) return;
    await upsert(SavedLightstick(
      mac: existing.mac,
      customName: existing.customName,
      lastConnected: existing.lastConnected,
    ));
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
