<div align="center">

<img src="assets/images/app_logo.png" alt="NachiGlow logo" width="180" />

# NachiGlow

**Bring your Nachimbong V1 back to life over Bluetooth.**

A fan-made Android app built with Flutter that controls the first-generation
Stray Kids lightstick directly over Bluetooth Low Energy — no servers,
no accounts, no official app required.

[![Flutter](https://img.shields.io/badge/Flutter-3.22%2B-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Android](https://img.shields.io/badge/Android-Bluetooth%20LE-3DDC84?logo=android&logoColor=white)](https://developer.android.com)
[![Protocol](https://img.shields.io/badge/BLE-V1%20protocol-E0113A)](#how-it-works)
[![Status](https://img.shields.io/badge/status-first%20beta-FFC400)](#status)

</div>

> **Unofficial fan project.** NachiGlow is not affiliated with, endorsed by,
> or supported by JYP Entertainment or Stray Kids. It is provided as-is,
> with no official support. Use it at your own risk.

---

## Why NachiGlow exists

The official app for the Nachimbong V1 no longer controls its lights, but
the hardware still works. NachiGlow speaks the lightstick's BLE protocol
directly, so a V1 that was left as a shelf decoration can glow again.

- **V1:** supported.
- **V2:** shown in the app for reference; control is not implemented yet.

## Features

- **4 real colors** — red, yellow, green and blue, the colors the V1
  actually produces over normal BLE (see [Limitations](#limitations)).
- **Color ring** with duo combinations (for example red + yellow,
  green + blue) and a color-expand animation on every pick.
- **Effects:** Party, Rainbow, Therapy (0.5x by default), Candle,
  Breathing, Flash, Two Colors, Gradient, Rotations/Custom sequences
  and Music mode that reacts to the beat through the microphone.
  Long-press a mode to reorder the list; the order is saved.
- **Saved lightsticks** with custom names and quick reconnect.
- **5 languages** — Spanish, English, Brazilian Portuguese, Korean and
  Japanese, each with its flag, saved automatically and applied live.
  English is the default.
- **Themes** — Crimson, Yellow, Green, Blue and Material You, with a
  reveal animation from the card you tap.
- **Battery estimate** by usage time (5 hours per set of batteries by
  default, editable), because the lightstick's own battery readout
  always reports 100%.
- **Sleep timer** — fixed options or a custom duration in minutes and
  seconds.
- **Backup** — export and import your theme, language, mode order and
  saved lightsticks as a JSON file.
- **Built-in FAQ** (the **?** button in Settings) with connection steps
  and common problems.
- Connection animation with a Wii-style shake and chime, reconnecting
  state with a reset hint, and a copyable BLE log in Settings for
  error reports by email.

## How to connect

1. Put **fresh batteries** in the lightstick. This matters more than
   anything else (see Troubleshooting).
2. Open NachiGlow and tap the V1 lightstick.
3. Tap your lightstick when it appears.
4. The lightstick lights up in a verification color — tap that same
   color on screen.
5. You are connected. Pick colors and effects.

**Do not pair the lightstick in your phone's Bluetooth settings.**
NachiGlow connects directly over BLE, so the lightstick will not show
as "connected" in system settings. That is normal.

## Build and run

Requirements: Flutter 3.22 or newer and an Android phone with
Bluetooth LE.

```bash
git clone https://github.com/oswaldo300/NachiGlow.git
cd NachiGlow
flutter pub get
flutter run
```

To regenerate the launcher icon after replacing
`assets/images/app_logo.png` with the logo:

```bash
dart run flutter_launcher_icons
flutter run
```

The adaptive icon keeps the logo inside the safe zone (12% inset)
so round and squircle masks do not crop it, and both the icon
background and the splash/start screen use the logo's crimson
(`#5C0108`), so there is no black frame or black bands.

## Troubleshooting

- **It disconnects on red or warm colors, or effects die after a few
  seconds:** weak batteries. This is the number one cause, even if
  the batteries "seem" new. One old battery mixed with new ones is
  enough to drop the voltage exactly on the colors that draw the
  most current.
- **Stuck on solid red and the button does nothing:** remove the
  batteries and put them back in to reset the lightstick. It has no
  power button. Then reconnect; if you land back on the home screen,
  tap your device again, and if the connection animation is still
  showing, please wait.
- **It does not appear in Bluetooth settings:** expected. Do not pair
  it there; connect from inside NachiGlow.
- **Orange looks yellow:** the orange-class preset is amber. It is
  the most orange this lightstick produces over normal BLE, and it
  looks more orange with fresh batteries in a dark room.
- **Battery percentage looks wrong:** it is an estimate by usage
  time, not a measurement. The lightstick always reports 100%.

## Limitations

- Only **4 real colors** — red, yellow, green and blue. Intermediate
  colors from the ring round to the nearest of those four.
- **No white.** The white preset collapses into the blue class and
  can lock the lightstick, so the app never sends it.
- **Native effects and "quick colors" do not respond** on this
  firmware: the official A4 command is acknowledged but produces no
  visible effect, so those options were removed instead of left
  broken.
- Brightness commands (A3) have no visible effect; Breathing is
  therefore driven by the app in steps, not a smooth dimmer.

## How it works

NachiGlow talks to the V1's custom BLE service directly: color
verification with a PIN handshake on first connection, preset color
frames, a 4-second heartbeat that reapplies the current color, and
automatic reconnection with backoff. Effects are generated by the app
sending preset colors in sequence, since the firmware's native
effects do not respond.

## Status

First beta. The core experience — connect, colors, effects, languages,
themes — is working and tested live on a real Nachimbong V1. Expect
rough edges, and please report problems from Settings with the BLE log
attached.

## Research notes: could the full color range be unlocked?

Everything below comes from live testing on a real V1 and from reading
the decompiled official V1 app. It is documented here so other fans
do not have to rediscover it.

- **Preset colors collapse into 4 classes.** The official table has
  28 presets, but over normal BLE the lightstick only produces
  `preset % 4` classes: blue, red, green and amber-yellow. That is
  why intermediate colors round to those four, why the "orange"
  preset lights green (same class as green) and amber is used
  instead, and why white (preset 0) falls into the blue class.
- **The working frame** is the A5 preset command with variant `02`
  (the verification-preview variant). Variant `01` alone lights
  nothing.
- **Direct RGB (A9) is ignored** by the firmware: no response, no
  color change.
- **Native effects (A4)** — Party, Therapy, Candle, Two Color,
  Rainbow — are acknowledged but produce no visible effect, exactly
  as sent by the official app. The official "quick colors" feature
  is the same A4 command.
- **Concert/seat channel exists.** Read-only concert queries from the
  official app were tested live: C3 did not respond, but **C6, C8
  and CA responded with all-zero payloads** — the channel is alive,
  but no seat or control data is stored on the lightstick.
- **The untested hypothesis:** in a concert, the official system
  writes seat/control data into the lightstick, and that state may
  be what unlocks the full color range. The official app contains
  seat-write commands, but **we have deliberately not tested them**:
  there is no known way to erase that data afterwards, and we do
  not want to risk leaving a lightstick in a broken state. If you
  experiment with this, you do so at your own risk.

---

<div align="center">

Made by a fan, for fans. Not affiliated with JYP Entertainment.

</div>
