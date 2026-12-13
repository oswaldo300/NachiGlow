import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ble/nachimbong_ble.dart';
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
          primary: Color(0xFFE53935),
          onPrimary: Colors.white,
          secondary: Color(0xFFB71C1C),
          onSecondary: Colors.white,
          tertiary: Color(0xFFFF5252),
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
            backgroundColor: const Color(0xFFE53935),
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

/// Pantalla de carga: el sticker del Nachimbong girando sobre negro.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    // Una vuelta cada 2 segundos.
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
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
    _spin.dispose();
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
            RotationTransition(
              turns: _spin,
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
                color: Color(0xFFE53935),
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
  final NachimbongBle _ble = NachimbongBle();
  bool _permissionsOk = false;

  @override
  void initState() {
    super.initState();
    _ble.addListener(_onBleChange);
    _requestPermissions();
  }

  @override
  void dispose() {
    _ble.removeListener(_onBleChange);
    _ble.dispose();
    super.dispose();
  }

  void _onBleChange() {
    if (mounted) setState(() {});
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
      permissionsOk: _permissionsOk,
      onRequestPermissions: _requestPermissions,
    );
  }
}
