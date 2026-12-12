# NachiGlow

App en Flutter para controlar lightsticks **Nachimbong** de Stray Kids por
Bluetooth, sin depender de la app oficial. Tema oscuro OLED con acento rojo.

- **V1:** soportado. Toca la tarjeta V1 en la pantalla principal para buscar
  el lightstick y conectarte.
- **V2:** próximamente. Se muestra en la pasarela de la pantalla principal,
  todavía sin conexión.

## Conexión (V1)

La app sigue el mismo flujo de emparejamiento que la app oficial:

1. Escaneo BLE buscando el dispositivo `Stray Kids Light Stick`.
2. Conexión GATT y activación de notificaciones.
3. Comando **B7**: el lightstick responde con el PIN que tiene guardado.
4. Si ya tiene PIN, se confirma directo con **AD** paso 2. Si no tiene PIN,
   el lightstick prende de un color y hay que tocar en pantalla el color
   que se vio (verificación de color); al acertar se registra un PIN nuevo
   con AD paso 1 y se confirma con AD paso 2.

Importante: el lightstick **no** debe estar vinculado desde los ajustes de
Bluetooth de Android; si aparece ahí como vinculado, desvincúlalo antes de
conectar desde NachiGlow.

## Protocolo BLE (V1)

Mapeado del APK oficial 1.0.8:

- **Servicio:** `87011111-ffcc-2222-0000-000000008888`
- **RX (escribir):** `000092a4-0000-1000-8000-00805f9b34fb`
- **TX (notificar):** `000092a5-0000-1000-8000-00805f9b34fb`
- **Tramas:** `FF <opcode> <len> <payload...> FF`
- **Comandos:** RGB directo `FF A9 03 R G B FF`, preset
  `FF A5 02 <0-27> 01 FF`, brillo `FF A3 01 <0-10> FF`, modos
  `FF A4 01 <1|2|4|5|6> FF`, encender `FF A5 02 00 01 FF`, apagar
  `FF A2 FF`, batería `FF B2 00 FF`.

## Funciones

- **Pantalla principal:** banner NachiGlow y pasarela deslizable V1/V2 con
  fotos reales de producto. Tocar la V1 inicia la búsqueda en la misma
  pantalla; la V2 muestra "Próximamente...".
- **Color:** rueda de color, 28 colores preset, brillo 0-10 y botón grande
  de encendido que brilla con el color actual.
- **Modos de efecto del lightstick (A4):** Party, Therapy, Candle,
  Two Color y Rainbow.
- **Modos de luz personalizados:** fijo, degradado, arcoíris, respiración,
  estrobo, personalizado (2-4 colores, con fundido o salto) y modo música
  audio-reactivo por micrófono. Velocidad ajustable de 0.5x a 3x.
- **Batería** y **registro BLE** con las tramas enviadas y recibidas en
  hexadecimal, útil para depurar la conexión.

## Cómo correrla

```powershell
git pull
flutter pub get
flutter run
```

Necesitas un teléfono Android con Bluetooth prendido y el lightstick cerca.
La app pide permisos de Bluetooth y ubicación para escanear, y micrófono
solo para el modo música.

## Cómo probarla

1. Desvincula el lightstick de los ajustes de Bluetooth de Android si
   aparece vinculado.
2. Prende el lightstick y abre la app.
3. Toca la tarjeta **V1** para buscar; debe aparecer
   "Stray Kids Light Stick".
4. Tócalo para conectar. Si aparece la verificación de color, toca en
   pantalla el color del que prendió el lightstick.
5. Ya en la pantalla de control, mueve la rueda de color y toca
   **Aplicar color**. Si la luz cambia, la conexión quedó confirmada.
6. El registro BLE ("Ver registro BLE") muestra las tramas TX/RX por si
   algo falla.

## Límites

- El sync oficial de concierto pasa por el servidor del fabricante y para
  conciertos nuevos solo se soporta la V2; NachiGlow controla la luz por
  Bluetooth directo, sin sync de concierto.
- Solo Android por ahora (iOS no está probado).
- Las fotos de la pasarela se cargan desde CDN de tiendas; sin internet se
  muestra un marcador en su lugar.
