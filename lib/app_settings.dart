import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Rojo carmesí del Nachimbong: el acento principal de la app.
const Color kCrimson = Color(0xFFDC143C);
const Color kCrimsonDeep = Color(0xFF8B0A24);
const Color kCrimsonLight = Color(0xFFFF5C73);

/// Acentos elegibles en Configuraciones.
enum AppAccent {
  crimson('Carmesí Nachimbong', kCrimson),
  red('Rojo', Color(0xFFFF1E00)),
  orange('Naranja', Color(0xFFFF6D00)),
  green('Verde', Color(0xFF00C853)),
  blue('Azul', Color(0xFF2962FF)),
  materialYou('Material You', kCrimson);

  const AppAccent(this.label, this.seed);
  final String label;
  final Color seed;
}

/// Preferencias de la app (tema y ajustes genéricos),
/// persistidas con SharedPreferences.
class AppSettings extends ChangeNotifier {
  AppAccent _accent = AppAccent.crimson;
  AppAccent get accent => _accent;

  bool _shareDiagnostics = false;
  bool get shareDiagnostics => _shareDiagnostics;

  bool _loaded = false;
  bool get loaded => _loaded;

  /// Acento dinámico del sistema (Material You, Android 12+),
  /// leído por canal nativo; null si no está disponible.
  Color? _dynamicSeed;
  Color? get dynamicSeed => _dynamicSeed;

  static const _accentKey = 'app_accent';
  static const _diagKey = 'share_diagnostics';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_accentKey);
    for (final a in AppAccent.values) {
      if (a.name == name) _accent = a;
    }
    _shareDiagnostics = prefs.getBool(_diagKey) ?? false;
    try {
      const channel = MethodChannel('nachiglow/dynamic_color');
      final argb = await channel.invokeMethod<int>('getAccent');
      if (argb != null) _dynamicSeed = Color(argb);
    } catch (_) {
      _dynamicSeed = null;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setAccent(AppAccent accent) async {
    _accent = accent;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accentKey, accent.name);
  }

  Future<void> setShareDiagnostics(bool value) async {
    _shareDiagnostics = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_diagKey, value);
  }

  /// Tema oscuro OLED con el acento elegido. Material You usa
  /// el acento dinámico del sistema como semilla si el
  /// teléfono lo expone (Android 12+); si no, cae al carmesí.
  ThemeData theme() {
    final seed = _accent == AppAccent.materialYou
        ? (_dynamicSeed ?? kCrimson)
        : _accent.seed;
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
      useMaterial3: true,
    );
  }
}
