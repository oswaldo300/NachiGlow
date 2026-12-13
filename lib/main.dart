import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ble/nachimbong_ble.dart';
import 'ble/saved_devices.dart';
import 'screens/control_screen.dart';
import 'screens/scan_screen.dart';

void main() {
  runApp(const NachimbongApp());
}

class NachimbongApp extends StatelessWidget {
  const NachimbongApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NachiGlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        // Toda la interfaz en la familia del rojo del Nachimbong,
        // sin tonos naranjas derivados del esquema automático.
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFE0113A),
          onPrimary: Colors.white,
          secondary: Color(0xFF9E0B25),
          onSecondary: Colors.white,
          tertiary: Color(0xFFFF4D6D),
          onTertiary: Colors.black,
          surface: Color(0xFF121212),
          onSurface: Colors.white,
        ),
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
            backgroundColor: const Color(0xFFE0113A),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}

/// Pantalla de carga: el sticker del Nachimbong meciéndose en
/// diagonal sobre negro, como cuando lo mueves en un concierto.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave;
  late final Animation<double> _swing;

  @override
  void initState() {
    super.initState();
    // Media vuelta diagonal de ida y vuelta, ~900 ms por balanceo.
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _swing = CurvedAnimation(parent: _wave, curve: Curves.easeInOutSine);
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomePage()),
        );
      }
    });
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _swing,
              builder: (context, child) {
                final t = _swing.value;
                // Inclinación base diagonal, balanceo entre -0.55 y
                // -0.05 rad, con un arco suave hacia arriba y un
                // ligero cambio de escala a mitad del movimiento.
                final angle = -0.55 + 0.50 * t;
                final arc = math.sin(math.pi * t);
                return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..translate(0.0, -18 * arc)
                    ..rotateZ(angle)
                    ..scale(1 + 0.04 * arc, 1 + 0.04 * arc),
                  child: child,
                );
              },
              child: Container(
                width: 180,
                height: 180,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: ClipOval(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Image.asset(
                      'assets/images/nachimbong_sticker.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              'NachiGlow',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Stray Kids Light Stick',
              style: TextStyle(
                fontSize: 14,
                color: Colors.white54,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 32),
            const SizedBox(
              width: 120,
              child: LinearProgressIndicator(
                color: Color(0xFFE0113A),
                backgroundColor: Colors.white12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final SavedDevicesStore _savedDevices = SavedDevicesStore();
  late final NachimbongBle _ble = NachimbongBle(savedDevices: _savedDevices);
  bool _permissionsOk = false;

  /// MACs a las que ya se les ofreció guardar en esta sesión, para
  /// no repetir el diálogo si el usuario lo salta o reconecta.
  final Set<String> _savePromptedMacs = {};

  @override
  void initState() {
    super.initState();
    _ble.addListener(_onBleChange);
    _savedDevices.load();
    _requestPermissions();
  }

  @override
  void dispose() {
    _ble.removeListener(_onBleChange);
    _ble.dispose();
    _savedDevices.dispose();
    super.dispose();
  }

  void _onBleChange() {
    if (mounted) setState(() {});
    _maybePromptSaveDevice();
  }

  /// Tras el primer emparejamiento exitoso con un lightstick no
  /// guardado, ofrece guardarlo con nombre personalizado. Si ya
  /// estaba guardado, solo actualiza su última conexión.
  void _maybePromptSaveDevice() {
    if (_ble.state != NachimbongState.connected) return;
    final mac = _ble.connectedMac;
    if (mac == null || !_savedDevices.loaded) return;
    if (_savedDevices.byMac(mac) != null) {
      _savedDevices.touch(mac);
      return;
    }
    if (_savePromptedMacs.contains(mac)) return;
    _savePromptedMacs.add(mac);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showSaveDeviceDialog(mac);
    });
  }

  Future<void> _showSaveDeviceDialog(String mac) async {
    final controller = TextEditingController(text: 'Lightstick de ');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A0308),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Guardar lightstick'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ponle un nombre para reconocerlo y conectar más rápido '
              'la próxima vez, sin buscarlo en el escaneo.',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                hintText: 'Lightstick de...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await _savedDevices.upsert(SavedLightstick(
      mac: mac,
      customName: name,
      lastConnected: DateTime.now(),
      // PIN del handshake recién hecho: la próxima conexión
      // confirma directo sin pedir verificación de color.
      pin1: _ble.lastPin1,
      pin2: _ble.lastPin2,
    ));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Guardado como "$name"')),
      );
    }
  }

  Future<void> _requestPermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();
    setState(() {
      _permissionsOk = statuses.values.every((s) => s.isGranted);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_ble.state == NachimbongState.connected) {
      return ControlScreen(ble: _ble);
    }
    return ScanScreen(
      ble: _ble,
      savedDevices: _savedDevices,
      permissionsOk: _permissionsOk,
      onRequestPermissions: _requestPermissions,
    );
  }
}
