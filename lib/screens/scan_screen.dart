import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../ble/nachimbong_ble.dart';

/// Pantalla de escaneo y conexión con el Nachimbong V1.
class ScanScreen extends StatelessWidget {
  const ScanScreen({
    super.key,
    required this.ble,
    required this.permissionsOk,
    required this.onRequestPermissions,
  });

  final NachimbongBle ble;
  final bool permissionsOk;
  final VoidCallback onRequestPermissions;

  @override
  Widget build(BuildContext context) {
    final isScanning = ble.state == NachimbongState.scanning;
    final isBusy = ble.state == NachimbongState.connecting ||
        ble.state == NachimbongState.handshaking ||
        ble.state == NachimbongState.verifyingColor;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nachimbong V1'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Banner Stray Kids en tarjeta blanca.
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Image.asset(
                'assets/images/stray_kids_logo.png',
                height: 52,
              ),
            ),
            const SizedBox(height: 12),
            // Ilustración del Nachimbong V1 en tarjeta blanca.
            Container(
              height: 150,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/images/nachimbong.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Control por Bluetooth para tu lightstick',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Prende el lightstick y acércalo al teléfono. La app busca el '
              'dispositivo "Stray Kids Light Stick".',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (!permissionsOk)
              FilledButton(
                onPressed: onRequestPermissions,
                child: const Text('Dar permisos de Bluetooth'),
              )
            else
              FilledButton.icon(
                onPressed: isScanning || isBusy
                    ? null
                    : () => ble.startScan(),
                icon: const Icon(Icons.bluetooth_searching),
                label: Text(isScanning ? 'Buscando...' : 'Buscar lightstick'),
              ),
            if (isScanning) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (isBusy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Text(
                ble.state == NachimbongState.handshaking
                    ? 'Haciendo el handshake AD...'
                    : 'Conectando...',
                textAlign: TextAlign.center,
              ),
            ],
            if (ble.state == NachimbongState.verifyingColor) ...[
              const SizedBox(height: 16),
              const Text(
                '¿De qué color prendió el lightstick? Toca ese color',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final choice in ble.verificationOptions)
                    GestureDetector(
                      onTap: () => ble.submitColorChoice(choice.preset),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: Color(choice.argb),
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.white38, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: Color(choice.argb).withOpacity(0.6),
                                  blurRadius: 18,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(choice.name),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            if (ble.state == NachimbongState.error && ble.error != null) ...[
              const SizedBox(height: 12),
              Text(
                ble.error!,
                style: const TextStyle(color: Colors.redAccent),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Dispositivos encontrados',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ble.scanResults.isEmpty
                  ? const Center(
                      child: Text('Nada por aquí todavía. Toca "Buscar".'),
                    )
                  : ListView.builder(
                      itemCount: ble.scanResults.length,
                      itemBuilder: (context, i) {
                        final result = ble.scanResults[i];
                        return _DeviceTile(
                          result: result,
                          enabled: !isBusy,
                          onTap: () => ble.connect(result.device),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.result,
    required this.enabled,
    required this.onTap,
  });

  final ScanResult result;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.lightbulb, color: Colors.redAccent),
        title: Text(result.device.platformName.isEmpty
            ? '(sin nombre)'
            : result.device.platformName),
        subtitle: Text(
            '${result.device.remoteId} · ${result.rssi} dBm'),
        trailing: const Icon(Icons.chevron_right),
        enabled: enabled,
        onTap: onTap,
      ),
    );
  }
}
