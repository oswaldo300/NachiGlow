# Nachimbong V1 — Control por Bluetooth

App en Flutter para controlar el lightstick **Nachimbong V1** de Stray Kids
(el de Steph) por Bluetooth, sin la app oficial. Modo oscuro, con el logo de
Stray Kids y el Nachimbong girando en la pantalla de carga.

## El protocolo (mapeado del APK oficial 1.0.8)

- **Servicio BLE:** `87011111-ffcc-2222-0000-000000008888`
- **RX (escribir):** `000092a4-0000-1000-8000-00805f9b34fb`
- **TX (notificar):** `000092a5-0000-1000-8000-00805f9b34fb`
- **Tramas:** `FF <opcode> <len> <payload...> FF`
- **Handshake AD al conectar:** la app pide un PIN (`FF AD 03 01 00 00 FF`),
  el stick responde con 2 bytes aleatorios y la app se los devuelve
  (`FF AD 03 02 <pin1> <pin2> FF`). Sin esto no hay control.
- **Comandos:** RGB directo `FF A9 03 R G B FF`, preset `FF A5 02 <0-27> 01 FF`,
  brillo `FF A3 01 <0-10> FF`, modos `FF A4 01 <1|2|4|5|6> FF`,
  encender `FF A5 02 00 01 FF`, apagar `FF A2 FF`, batería `FF B2 00 FF`.

Análisis completo en `../analisis-bluetooth.md`.

## Funciones

- **Pantalla de carga:** el sticker del Nachimbong girando sobre negro con el
  texto "Nachimbong V1" (~2 s) al arrancar la app.
- **Banner Stray Kids:** el logo de letras en tarjeta blanca en la pantalla
  de escaneo, y el logo circular SKZ en el AppBar de control.
- **Color:** rueda de color, 28 colores preset, brillo 0-10, botón grande de
  encendido que brilla con el color actual.
- **Modos de efecto del lightstick (A4):** Party, Therapy, Candle,
  Two Color, Rainbow.
- **Modos de luz (shows personalizados, `lib/ble/light_modes.dart`):**
  la app manda los comandos RGB sola con un timer de 100 ms (máx ~10 cmd/s).
  - **Fijo:** un solo color.
  - **Degradado:** funde entre 2 colores que eliges tocando los círculos
    (se pintan con el color actual de la rueda).
  - **Arcoíris:** el tono gira 0-360 continuamente.
  - **Respiración:** el brillo sube y baja.
  - **Estrobo:** alterna color y apagado rápido.
  - **Personalizado:** recorre 2-4 colores que eliges, con fundido o salto.
  - Velocidad ajustable de 0.5x a 3x. El show se para solo al cambiar de
    modo, apagar la luz o desconectar.
- **Modo Música (audio-reactivo):** escucha por el micrófono del teléfono
  (permiso RECORD_AUDIO). Cada golpe de la música cambia de color y el
  brillo sigue el volumen. Muestra una barra con el nivel que está
  escuchando.
- **Batería** y **registro BLE** con los bytes enviados y recibidos.

## Modo Música: cómo funciona el audio

El micrófono capta la música que sale del altavoz del teléfono y el sonido
ambiente de un concierto. La captura directa del audio interno **no** está
disponible para apps normales en Android, así que este modo usa el micrófono.
Consejos: sube el volumen del teléfono y acércalo al altavoz, o en un
concierto deja el teléfono cerca de ti. Cada golpe (subida brusca de volumen)
cambia al siguiente color y el brillo sigue el volumen general.

## Logo de la app

El icono se genera desde el sticker del Nachimbong (`assets/images/`) con
fondo negro, usando `flutter_launcher_icons` (ya configurado en
`pubspec.yaml`). En la PC con Flutter instalado, correr:

```powershell
flutter pub get
dart run flutter_launcher_icons
```

Eso reemplaza los iconos en `android/app/src/main/res/mipmap-*/`.

## Verificación (10 dic 2026)

- `flutter pub get` — OK, dependencias resueltas con el `pubspec.lock` incluido.
- `flutter analyze` — **sin errores ni advertencias** (Flutter 3.24.5 / Dart 3.5.4).
- El APK todavía no se ha compilado aquí (no hay Android SDK en esta máquina);
  la primera compilación real será `flutter run` en tu PC con el SDK de Android.
- El zip no incluye `android/local.properties` ni `.dart_tool/`: Flutter los
  genera solo en tu PC con la ruta correcta de tu SDK.

## Cómo correrla

```powershell
cd nachimbong_controller
flutter pub get
flutter run
```

Necesitas un teléfono Android con Bluetooth prendido y el lightstick cerca.
La app pide permisos de Bluetooth, ubicación y micrófono (solo para el modo
música). El primer arranque muestra la pantalla de carga con el Nachimbong
girando.

## Cómo probarla (primer test en vivo)

1. Prende el lightstick de Steph y abre la app.
2. Toca **Buscar lightstick** — debe aparecer "Stray Kids Light Stick".
3. Tócalo para conectar. La app hace el handshake AD sola.
4. En la pantalla de control, mueve la rueda de color y toca **Aplicar**.
   Si la luz cambia de color, el protocolo está confirmado.
5. Prueba un show: toca **Arcoíris** y luego **Parar show**. Prueba el
   **Degradado** eligiendo 2 colores y la velocidad.
6. Prueba el **Modo Música**: pon una canción en el teléfono, toca
   **Música** y dale permiso de micrófono. La luz debe cambiar con los
   golpes y el brillo con el volumen.
7. El registro BLE (botón "Ver registro BLE") muestra los bytes enviados
   y recibidos en hexadecimal.

## Qué falta por verificar en vivo

- Si el handshake AD es obligatorio o los comandos funcionan sin él.
- El significado del último byte de `A5` (`01` aplicar vs `02` "lotto").
- Los valores RGB exactos de los 28 colores preset (la app usa tonos HSV
  aproximados para los botones; el comando RGB directo no los necesita).
- Si algún teléfono pide emparejamiento BLE clásico (bonding).
- La sensibilidad del modo música con música real de concierto.

## Límites

- **Conciertos:** el sync oficial de concierto pasa por el servidor
  (`app.cocoaent.com`) y para conciertos nuevos JYP solo soporta el V2.
  Esta app controla la luz por Bluetooth directo, no hace sync de concierto.
- Solo Android por ahora (iOS no está probado).
