# ClipSync

Copy on one device, paste on another. ClipSync keeps the clipboard in sync
between your Windows PCs and Android phones over your local network, securely and
without any cloud, accounts, or sign-ups.

<p align="center">
  <img src="docs/screenshots/windows-devices.png" alt="ClipSync on Windows" width="760">
</p>

## Why you'll like it

- It just works on your Wi-Fi/LAN. Devices find each other automatically.
- Private by design. Clipboard data is end-to-end encrypted and never leaves your network.
- One-tap pairing with a 6-digit code, like pairing Bluetooth.
- Lives quietly in the background. Windows tray app; Android foreground service.
- Looks native. Follows your Windows/Android accent color and light/dark theme.

## Features

- Automatic device discovery on the LAN (mDNS)
- Secure pairing with a 6-digit PIN (X25519 key exchange, resistant to man-in-the-middle)
- End-to-end encrypted transfer (ChaCha20-Poly1305)
- Text sync on Windows and Android; image sync between Windows PCs
- Two-way, send-only, or receive-only sync direction
- Optional desktop/phone notification and sound when a clip arrives
- Sounds for pairing requests, successful pairing, and unpairing
- Unpair and rename stay in sync across both devices
- Windows: minimize-to-tray, optional start on login (silent)
- Android: runs in the background, plus a "Send clipboard" button and share-sheet

## Screenshots

| Windows | Android (pairing) |
| --- | --- |
| <img src="docs/screenshots/windows-devices.png" alt="Windows" width="430"> | <img src="docs/screenshots/android-pairing.png" alt="Android pairing" width="220"> |

## How to use

1. Install ClipSync on two or more devices on the same Wi-Fi/LAN.
2. Open the app on each device. They appear under "Discovered on this network".
3. Tap/click "Pair" on one device. A 6-digit code shows on both screens.
4. If the codes match, confirm "Codes match" on both. Done.
5. Copy something on one device, paste it on the other.

That's it. Paired devices reconnect automatically whenever they're on the same network.

## How it works

```
Copy  ->  Sync Engine  ->  Encrypted TCP  ->  Peer  ->  Paste
            ^                                            |
            +---------------- mDNS discovery ------------+
```

- Discovery: devices advertise and find each other via mDNS (`_clipsync._tcp`).
- Pairing: an X25519 key exchange derives a shared key; the matching 6-digit PIN
  (shown on both devices) confirms there's no man-in-the-middle.
- Sync: each clip is encrypted per-peer with ChaCha20-Poly1305 and sent over TCP.
- Keys are stored securely on each device (Windows Credential Store / Android Keystore).

## Settings overview

| Setting | What it does |
| --- | --- |
| Sync (master toggle) | Turn all syncing on/off |
| Sync direction | Two-way, Send only, or Receive only |
| Show notification | Show a notification when a clip is received (desktop toast / Android status bar) |
| Play sound | Play a sound when a clip is received |
| Appearance | System (default), Light, or Dark; accent follows the OS |
| Device name | The name other devices see |
| Start on Windows login | Windows only; optionally start minimized to the tray |
| Run in background | Android only; keep syncing while the app is closed |

Notifications and sound are both off by default; turn on whichever you prefer.

## Install

### Windows

Download `ClipSync-Setup-<version>.exe` and run it. It installs per-user
(no admin prompt) and can optionally start on login. The app minimizes to the
system tray; right-click the tray icon for quick actions.

### Android

Install `ClipSync-<version>.apk` (enable "install unknown apps" if prompted).
On first launch, allow the notification permission and, for reliable background
sync, disable battery optimization for ClipSync when asked.

## Build from source

Requirements:

- Flutter SDK
- Windows build: Visual Studio with the "Desktop development with C++" workload, and
  [Inno Setup 6](https://jrsoftware.org/isdl.php) for the installer
- Android build: Android SDK + a configured JDK

Run in development:

```powershell
flutter pub get
flutter run -d windows      # or: flutter run -d <android-device>
```

Build a full release (both platforms) into the `release\` folder:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build_release.ps1
```

Produces (named from the `pubspec.yaml` version):

- `release\ClipSync-Setup-<version>.exe`
- `release\ClipSync-<version>.apk`

Build a single platform with `-Target windows` or `-Target android`. To build only
the Windows installer, you can also run `scripts\build_installer.ps1`.

## Releasing an update

1. Bump `version:` in `pubspec.yaml` and `MyAppVersion` in `installer\setup.iss`.
2. Run `scripts\build_release.ps1`.

The Windows installer upgrades in place (same app id): it closes the running app,
replaces the files, and relaunches it. Your settings and paired devices are kept
(they're stored in `%AppData%`, not in the install folder).

## Android background behavior (good to know)

- Receiving (PC -> phone) works in the background via a foreground service.
- Sending (phone -> PC):
  - Auto-sends while the app is open.
  - When closed, use the "Send clipboard" button or Android's Share menu
    ("Share -> ClipSync").
  - Fully automatic background sending isn't possible: Android 10+ blocks apps
    from reading the clipboard in the background.
- Pressing Back minimizes the app (keeps syncing). Swiping it away from Recents
  stops the service on most phones; reopen to resume.
- Some manufacturers (Xiaomi/MIUI, Oppo, Huawei) kill background services unless
  you disable battery optimization for the app.

## Troubleshooting

- No devices found: make sure both are on the same Wi-Fi/LAN, and that the network
  allows mDNS/multicast (some routers use "AP isolation" that blocks this).
- Firewall prompt on Windows / network prompt on Android: allow it on private networks.
- Windows shows the old icon after updating: it's the shell icon cache; it refreshes
  on reboot (the installer also refreshes it automatically).
- Android background sync stops: disable battery optimization for ClipSync.

## Tech stack

- Flutter (Windows + Android), shared Dart sync core
- mDNS discovery (`nsd`), TCP transport (`dart:io`)
- Crypto via `cryptography` (X25519, HKDF, ChaCha20-Poly1305)
- Windows: `win32`/`win32_clipboard`, `window_manager`, `tray_manager`,
  `local_notifier`, `launch_at_startup`
- Android: `flutter_foreground_task`, `flutter_local_notifications`
- `audioplayers`, `system_theme`, `flutter_secure_storage`

## Project layout

```
lib/
  models/          App settings and data models
  services/        Sync engine, crypto, transport, discovery, clipboard, sounds
  ui/              Desktop shell + shared pages
  ui/mobile/       Android shell
installer/         Inno Setup script
scripts/           Build scripts (installer + full release)
```

## Privacy

ClipSync has no servers and no telemetry. Clipboard contents only travel
directly between devices you have paired, encrypted end-to-end on your own network.
