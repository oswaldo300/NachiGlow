import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Jingle corto propio al conectar: arpegio sintetizado en
/// código (sin audio con copyright). Genera un WAV PCM en
/// memoria la primera vez, lo guarda en temporal y lo
/// reproduce. Notas: Mi5-Sol#5-Si5-Mi6 con envolvente suave,
/// ~0.7 s, timbre tipo campanita.
class ConnectJingle {
  static final AudioPlayer _player = AudioPlayer();
  static String? _path;

  static Future<void> play() async {
    try {
      _path ??= await _renderWav();
      await _player.stop();
      await _player.play(DeviceFileSource(_path!));
    } catch (_) {
      // Sin sonido si algo falla: la vibración ya avisa.
    }
  }

  static Future<String> _renderWav() async {
    const sampleRate = 44100;
    const notes = [659.25, 830.61, 987.77, 1318.51]; // E5 G#5 B5 E6
    const noteGap = 0.11; // s entre inicios de nota
    const duration = 0.85;
    final total = (sampleRate * duration).round();
    final samples = Float64List(total);
    for (var n = 0; n < notes.length; n++) {
      final start = (n * noteGap * sampleRate).round();
      final freq = notes[n];
      for (var i = start; i < total; i++) {
        final t = (i - start) / sampleRate;
        final env = math.exp(-t * 6.0);
        final v = math.sin(2 * math.pi * freq * t) * 0.75 +
            math.sin(2 * math.pi * freq * 2 * t) * 0.22 +
            math.sin(2 * math.pi * freq * 3 * t) * 0.08;
        samples[i] += v * env * 0.5;
      }
    }
    final bytes = BytesBuilder();
    final dataSize = total * 2;
    void str(String s) => bytes.add(s.codeUnits);
    void u32(int v) =>
        bytes.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
    void u16(int v) =>
        bytes.add((ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List());
    str('RIFF');
    u32(36 + dataSize);
    str('WAVEfmt ');
    u32(16);
    u16(1); // PCM
    u16(1); // mono
    u32(sampleRate);
    u32(sampleRate * 2);
    u16(2);
    u16(16);
    str('data');
    u32(dataSize);
    final pcm = ByteData(dataSize);
    for (var i = 0; i < total; i++) {
      final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
      pcm.setInt16(i * 2, v, Endian.little);
    }
    bytes.add(pcm.buffer.asUint8List());
    final file = File('${Directory.systemTemp.path}/nachiglow_connect.wav');
    await file.writeAsBytes(bytes.toBytes(), flush: true);
    return file.path;
  }
}
