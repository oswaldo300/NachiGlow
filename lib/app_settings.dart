import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';

/// Rojo carmesí del Nachimbong: el acento por defecto.
/// Son variables (no const) porque siguen en vivo al acento
/// elegido en Configuraciones: AppSettings las actualiza al
/// cargar y al cambiar el tema, y toda la UI que las usa se
/// repinta sin reiniciar la app.
Color kCrimson = const Color(0xFFDC143C);
Color kCrimsonDeep = const Color(0xFF8B0A24);
Color kCrimsonLight = const Color(0xFFFF5C73);

/// Acentos elegibles en Configuraciones.
enum AppAccent {
  crimson('Carmesí', Color(0xFFDC143C)),
  yellow('Amarillo', Color(0xFFFFC400)),
  green('Verde', Color(0xFF00C853)),
  blue('Azul', Color(0xFF2962FF)),
  materialYou('Material You', Color(0xFFDC143C));

  const AppAccent(this.label, this.seed);
  final String label;
  final Color seed;
}

/// Preferencias de la app (tema y ajustes genéricos),
/// persistidas con SharedPreferences.
class AppSettings extends ChangeNotifier {
  AppAccent _accent = AppAccent.crimson;
  AppAccent get accent => _accent;

  AppLanguage _language = AppLanguage.en;
  AppLanguage get language => _language;

  /// Campanita al conectar (por defecto encendida).
  bool _connectionSound = true;
  bool get connectionSound => _connectionSound;

  /// Orden de modos de luz elegido por el usuario (nombres de
  /// LightMode), persistido como idioma/tema.
  List<String> _modeOrder = List.of(defaultModeOrder);
  List<String> get modeOrder => List.unmodifiable(_modeOrder);

  static const List<String> defaultModeOrder = [
    'strobe',
    'breathing',
    'party',
    'rainbow',
    'rotations',
    'gradient',
    'therapy',
    'candle',
    'twoColor',
    'music',
  ];

  bool _loaded = false;
  bool get loaded => _loaded;

  /// Acento dinámico del sistema (Material You, Android 12+),
  /// leído por canal nativo; null si no está disponible.
  Color? _dynamicSeed;
  Color? get dynamicSeed => _dynamicSeed;

  static const _accentKey = 'app_accent';
  static const _languageKey = 'app_language';
  static const _connSoundKey = 'connection_sound';
  static const _modeOrderKey = 'mode_order';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_accentKey);
    for (final a in AppAccent.values) {
      if (a.name == name) _accent = a;
    }
    // El tema naranja pasó a amarillo; migra la preferencia.
    if (name == 'orange') _accent = AppAccent.yellow;
    _connectionSound = prefs.getBool(_connSoundKey) ?? true;
    final savedOrder = prefs.getStringList(_modeOrderKey);
    if (savedOrder != null && savedOrder.isNotEmpty) {
      // Solo modos conocidos; los nuevos se agregan al final.
      _modeOrder = [
        ...savedOrder.where(defaultModeOrder.contains),
        ...defaultModeOrder.where((m) => !savedOrder.contains(m)),
      ];
    }
    final lang = prefs.getString(_languageKey);
    for (final l in AppLanguage.values) {
      if (l.name == lang) _language = l;
    }
    currentLanguage = _language;
    try {
      const channel = MethodChannel('nachiglow/dynamic_color');
      final argb = await channel.invokeMethod<int>('getAccent');
      if (argb != null) _dynamicSeed = Color(argb);
    } catch (_) {
      _dynamicSeed = null;
    }
    _applyAccentGlobals();
    _loaded = true;
    notifyListeners();
  }

  /// Color semilla efectivo del tema actual.
  Color get seedColor => _accent == AppAccent.materialYou
      ? (_dynamicSeed ?? const Color(0xFFDC143C))
      : _accent.seed;

  bool get materialYouAvailable => _dynamicSeed != null;

  void _applyAccentGlobals() {
    final seed = seedColor;
    kCrimson = seed;
    kCrimsonDeep = Color.lerp(seed, Colors.black, 0.38)!;
    kCrimsonLight = Color.lerp(seed, Colors.white, 0.35)!;
  }

  Future<void> setAccent(AppAccent accent) async {
    _accent = accent;
    if (accent == AppAccent.materialYou && _dynamicSeed == null) {
      try {
        const channel = MethodChannel('nachiglow/dynamic_color');
        final argb = await channel.invokeMethod<int>('getAccent');
        if (argb != null) _dynamicSeed = Color(argb);
      } catch (_) {
        _dynamicSeed = null;
      }
    }
    _applyAccentGlobals();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accentKey, accent.name);
  }

  /// Cambia el idioma, lo aplica en vivo y lo guarda:
  /// queda fijo hasta que el usuario lo cambie otra vez.
  Future<void> setLanguage(AppLanguage language) async {
    _language = language;
    currentLanguage = language;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, language.name);
  }

  Future<void> setConnectionSound(bool value) async {
    _connectionSound = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_connSoundKey, value);
  }

  Future<void> setModeOrder(List<String> order) async {
    _modeOrder = List.of(order);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_modeOrderKey, _modeOrder);
  }

  /// Copia de seguridad JSON: tema, idioma, sonido, orden de
  /// modos, lightsticks guardados y uso de batería por MAC.
  Future<String> exportBackup() async {
    final prefs = await SharedPreferences.getInstance();
    final battery = <String, int>{};
    for (final key in prefs.getKeys()) {
      if (key.startsWith('battery_usage_seconds_')) {
        battery[key] = prefs.getInt(key) ?? 0;
      }
    }
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'NachiGlow',
      'backupVersion': 1,
      'accent': _accent.name,
      'language': _language.name,
      'connectionSound': _connectionSound,
      'modeOrder': _modeOrder,
      'savedLightsticks': prefs.getString('saved_lightsticks_v1'),
      'batteryUsage': battery,
    });
  }

  /// Restaura una copia exportada. Devuelve false si el JSON
  /// no es una copia válida de NachiGlow.
  Future<bool> importBackup(String jsonText) async {
    try {
      final data = jsonDecode(jsonText) as Map<String, dynamic>;
      if (data['app'] != 'NachiGlow') return false;
      // Validate saved lightsticks before mutating anything: a
      // malformed backup must not overwrite the current store.
      final savedRaw = data['savedLightsticks'];
      String? savedNormalized;
      if (savedRaw != null) {
        if (savedRaw is! String) return false;
        final decoded = jsonDecode(savedRaw);
        if (decoded is! List) return false;
        final macPattern =
            RegExp(r'^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$');
        final entries = <Map<String, dynamic>>[];
        for (final e in decoded) {
          if (e is! Map) return false;
          final mac = e['mac'];
          final customName = e['customName'];
          final lastConnected = e['lastConnected'];
          final pin1 = e['pin1'];
          final pin2 = e['pin2'];
          if (mac is! String || !macPattern.hasMatch(mac)) return false;
          if (customName is! String || customName.isEmpty) return false;
          if (lastConnected != null &&
              (lastConnected is! String ||
                  DateTime.tryParse(lastConnected) == null)) {
            return false;
          }
          bool validPin(Object? pin) =>
              pin == null || (pin is num && pin >= 0 && pin <= 255);
          if (!validPin(pin1) || !validPin(pin2)) return false;
          entries.add({
            'mac': mac,
            'customName': customName,
            'lastConnected': lastConnected ??
                DateTime.fromMillisecondsSinceEpoch(0).toIso8601String(),
            if (pin1 != null) 'pin1': (pin1 as num).toInt(),
            if (pin2 != null) 'pin2': (pin2 as num).toInt(),
          });
        }
        savedNormalized = jsonEncode(entries);
      }
      final prefs = await SharedPreferences.getInstance();
      final accentName = data['accent'] as String?;
      for (final a in AppAccent.values) {
        if (a.name == accentName) _accent = a;
      }
      if (accentName == 'orange') _accent = AppAccent.yellow;
      final langName = data['language'] as String?;
      for (final l in AppLanguage.values) {
        if (l.name == langName) _language = l;
      }
      currentLanguage = _language;
      _connectionSound = data['connectionSound'] as bool? ?? true;
      final order = (data['modeOrder'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList();
      if (order != null && order.isNotEmpty) {
        _modeOrder = [
          ...order.where(defaultModeOrder.contains),
          ...defaultModeOrder.where((m) => !order.contains(m)),
        ];
      }
      if (savedNormalized != null) {
        await prefs.setString('saved_lightsticks_v1', savedNormalized);
      }
      final battery = data['batteryUsage'] as Map<String, dynamic>?;
      if (battery != null) {
        for (final e in battery.entries) {
          if (e.key.startsWith('battery_usage_seconds_')) {
            await prefs.setInt(e.key, (e.value as num).toInt());
          }
        }
      }
      await prefs.setString(_accentKey, _accent.name);
      await prefs.setString(_languageKey, _language.name);
      await prefs.setBool(_connSoundKey, _connectionSound);
      await prefs.setStringList(_modeOrderKey, _modeOrder);
      _applyAccentGlobals();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Tema oscuro OLED con el acento elegido. Material You usa
  /// el acento dinámico del sistema como semilla si el
  /// teléfono lo expone (Android 12+); si no, cae al carmesí.
  ThemeData theme() {
    final seed = seedColor;
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    ).copyWith(
      primary: seed,
      surface: const Color(0xFF121212),
    );
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: Colors.black,
      colorScheme: scheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.black,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        selectedColor: seed.withValues(alpha: 0.28),
        checkmarkColor: seed,
        side: BorderSide(color: seed.withValues(alpha: 0.45)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? seed : Colors.white54,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? seed.withValues(alpha: 0.4)
              : Colors.white12,
        ),
      ),
      listTileTheme: ListTileThemeData(iconColor: seed),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: seed),
      // Avisos con el color del tema, nunca blancos planos.
      snackBarTheme: SnackBarThemeData(
        backgroundColor: seed,
        contentTextStyle: const TextStyle(color: Colors.white),
        actionTextColor: Colors.white,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      bannerTheme: MaterialBannerThemeData(
        backgroundColor: seed.withValues(alpha: 0.92),
        contentTextStyle: const TextStyle(color: Colors.white),
      ),
      useMaterial3: true,
    );
  }
}
