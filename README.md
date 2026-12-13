<div align="center">

<img src="assets/images/app_logo.png" alt="Logo de NachiGlow" width="160" />

# NachiGlow

**Controla tu Nachimbong por Bluetooth, sin depender de la app oficial.**

Una app Android en Flutter que revive el control de luces del lightstick
de Stray Kids de primera generación: color libre, efectos, shows
personalizados y modo música audio-reactivo, todo por BLE directo.

[![Flutter](https://img.shields.io/badge/Flutter-3.22%2B-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Android](https://img.shields.io/badge/Android-Bluetooth%20LE-3DDC84?logo=android&logoColor=white)](https://developer.android.com)
[![Protocolo](https://img.shields.io/badge/BLE-protocolo%20V1-E0113A)](#cómo-funciona)
[![Licencia](https://img.shields.io/badge/licencia-por%20definir-lightgrey)](#licencia)

</div>

---

## Qué hace

NachiGlow se conecta al **Nachimbong V1** por Bluetooth Low Energy y
controla su luz en tiempo real. La app oficial de la V1 ya no controla
las luces, pero el hardware sigue respondiendo: NachiGlow habla su
protocolo directamente, sin servidores ni cuentas.

- **V1:** soportado. Toca la tarjeta V1 en la pantalla principal para
  buscar el lightstick y conectarte.
- **V2:** planeado. Se muestra en la pasarela de la pantalla principal
  como «Próximamente...», todavía sin conexión.

## Funciones

- **Color libre:** rueda de color con envío en vivo, 28 colores preset
  del propio lightstick y brillo de 0 a 10.
- **Orbe de encendido:** botón grande que brilla con el color actual;
  tócalo para prender o apagar.
- **Modos de efecto del lightstick:** Party, Therapy, Candle,
  Two Color y Rainbow (comando A4 del firmware).
- **Shows personalizados**, estilo teclado gamer: fijo, degradado,
  arcoíris, respiración, estrobo y personalizado (2 a 4 colores, con
  fundido o salto), con velocidad ajustable de 0.5x a 3x.
- **Modo música:** el micrófono escucha el ritmo y la luz baila con
  cada golpe; el brillo sigue el volumen.
- **Conexión robusta:** emparejamiento idéntico al de la app oficial,
  reconexión automática si el enlace se cae y keep-alive de batería.
- **Registro BLE en vivo:** cada trama enviada y recibida en
  hexadecimal, con botón para copiarlo y depurar cualquier falla.
- **Diseño premium:** negro OLED puro, acentos carmesí y tarjetas de
  cristal con transiciones suaves.

## Cómo funciona

### Emparejamiento

NachiGlow sigue el mismo flujo que la app oficial:

1. Escaneo BLE buscando el dispositivo `Stray Kids Light Stick`.
2. Conexión GATT, descubrimiento de servicios y activación de
   notificaciones.
3. Calentamiento **B4** (versión de firmware) y comando **B7**: el
   lightstick responde con el PIN que tiene guardado.
4. Si ya tiene PIN, se confirma directo con **AD** paso 2. Si no
   tiene PIN, el lightstick prende de un color y hay que tocar en
   pantalla el color que se vio (**verificación de color**); al
   acertar se registra un PIN nuevo con AD paso 1 y se confirma con
   AD paso 2.
5. Al terminar, el lightstick se prende con el último color usado y
   queda listo para controlar.

> **Importante:** el lightstick **no** debe estar vinculado desde los
> ajustes de Bluetooth de Android. Si aparece ahí como vinculado,
> desvincúlalo antes de conectar desde NachiGlow. El emparejamiento
> es por PIN interno (AD), no por bonding de Android.

### Protocolo BLE (V1)

Mapeado a partir del APK oficial 1.0.8. No es Nordic UART: la V1 usa
su propio servicio y tramas `FF <opcode> <len> <payload...> FF`.

| Elemento | Valor |
| --- | --- |
| Servicio | `87011111-ffcc-2222-0000-000000008888` |
| RX (escribir, app → lightstick) | `000092a4-0000-1000-8000-00805f9b34fb` |
| TX (notificar, lightstick → app) | `000092a5-0000-1000-8000-00805f9b34fb` |
| Nombre anunciado | `Stray Kids Light Stick` |

| Comando | Trama | Descripción |
| --- | --- | --- |
| Encender | `FF A5 02 <preset> 01 FF` | Prende con un color preset (0–27; el 0 es blanco) |
| Apagar | `FF A2 FF` | Apaga el LED |
| Brillo | `FF A3 01 <0–10> FF` | Nivel de brillo |
| Modo de efecto | `FF A4 01 <modo> FF` | 1 Party, 2 Therapy, 4 Candle, 5 Two Color, 6 Rainbow |
| Color preset | `FF A5 02 <0–27> 01 FF` | Color del catálogo interno |
| Vista previa | `FF A5 02 <preset> 02 FF` | Color de la verificación al emparejar |
| Color RGB directo | `FF A9 03 R G B FF` | Cualquier color, sin precursor |
| Batería | `FF B2 00 FF` | Responde por notificación con la carga en el byte 3 |
| Firmware | `FF B4 00 FF` / `FF B7 00 FF` | Versión; el B7 además trae el PIN guardado |
| Registro AD | `FF AD 03 01 00 00 FF` | Paso 1: el lightstick genera un PIN |
| Confirmación AD | `FF AD 03 02 <pin1> <pin2> FF` | Paso 2: confirma el PIN |

Las respuestas llegan por notificación (en la práctica, por la
característica `92a4`) con el mismo formato de trama. Todas las
escrituras de NachiGlow salen serializadas por una cola, con registro
hexadecimal de cada trama TX y RX.

## Dispositivos soportados

| Lightstick | Estado |
| --- | --- |
| Nachimbong V1 (Stray Kids Light Stick) | ✅ Soportado |
| Nachimbong Ver. 2 | 🚧 Planeado |

Solo Android por ahora; iOS no está probado.

## Compilar y correr

Requisitos:

- **Flutter** 3.22 o superior (desarrollado con versiones recientes
  de Flutter y Dart 3).
- **JDK 17** para compilar Android (versiones más nuevas de Java
  rompen el Gradle del proyecto). Si tienes varios JDK, apunta
  Flutter al 17 con `flutter config --jdk-dir <ruta-al-jdk-17>`.
- Un teléfono Android con Bluetooth prendido y el lightstick cerca.

```powershell
git clone https://github.com/oswaldo300/NachiGlow.git
cd NachiGlow
flutter pub get
flutter run
```

La app pide permisos de Bluetooth y ubicación para escanear, y
micrófono solo al activar el modo música.

### Icono de la app

El icono lanzador se genera desde el logo del proyecto:

```powershell
# Guardar el logo como assets/images/app_logo.png y correr:
dart run flutter_launcher_icons
```

## Cómo probarla

1. Desvincula el lightstick de los ajustes de Bluetooth de Android si
   aparece vinculado.
2. Prende el lightstick y abre la app.
3. Toca la tarjeta **V1** para buscar; debe aparecer
   «Stray Kids Light Stick».
4. Tócalo para conectar. Si aparece la verificación de color, toca en
   pantalla el color del que prendió el lightstick.
5. Ya en la pantalla de control, mueve la rueda de color: la luz debe
   seguirla en vivo.
6. Si algo falla, abre **Ver registro BLE**, cópialo con el botón y
   compártelo al reportar el problema: ahí se ven las tramas exactas.

## Estructura del proyecto

```text
lib/
├── main.dart                  # Tema, splash y navegación
├── ble/
│   ├── nachimbong_ble.dart    # Servicio BLE: escaneo, handshake y comandos
│   └── light_modes.dart       # Motor de shows y modo música
└── screens/
    ├── scan_screen.dart       # Inicio: pasarela V1/V2, escaneo y conexión
    └── control_screen.dart    # Control: color, modos, shows y batería
assets/
└── images/                    # Logo de la app y logo de letras
```

## Roadmap

- [ ] Soporte para Nachimbong Ver. 2
- [ ] Fotos de producto locales con fondo transparente en la pasarela
- [ ] Guardar colores y shows favoritos
- [ ] Publicar APK en Releases

## Límites conocidos

- El sync oficial de concierto pasa por el servidor del fabricante y
  para conciertos nuevos solo se soporta la V2; NachiGlow controla la
  luz por Bluetooth directo, sin sync de concierto.
- Los colores preset de la pantalla son aproximados (el APK oficial
  no trae sus valores RGB exactos).
- Las fotos de la pasarela se cargan desde CDN de tiendas; sin
  internet se muestra un marcador en su lugar.

## Contribuir

Los issues y pull requests son bienvenidos. Para cambios de código,
usa mensajes de commit en inglés con formato
[Conventional Commits](https://www.conventionalcommits.org/)
(`feat:`, `fix:`, `docs:`...), un commit por cambio. Si reportas una
falla de conexión, incluye el registro BLE copiado desde la app.

## Licencia

Licencia por definir. Mientras tanto, el código se comparte para uso
personal y estudio.

## Aviso

NachiGlow es un proyecto de fans, sin afiliación con Stray Kids, JYP
Entertainment ni el fabricante del lightstick. «Stray Kids» y
«Nachimbong» son marcas de sus respectivos dueños.
