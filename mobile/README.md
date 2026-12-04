# Wallhue — Flutter app

Android-first wall repainting app. See the [root README](../README.md) for the
full setup, backend instructions, and device networking.

```bash
flutter pub get
flutter run
```

The app signs in against `/api/auth/*`, stores the token pair in secure storage,
and attaches the access token to protected calls with refresh rotation.

It probes for a reachable backend before the first request, so the same build
works in the Android emulator (`10.0.2.2`), with an `adb reverse` tunnel
(`127.0.0.1`), and on a phone using the LAN fallback. Override the defaults with:

```bash
flutter run --dart-define=API_BASE=http://<mac-lan-ip>:8000
# or change only the auto-probe fallback:
flutter run --dart-define=LAN_BASE=http://<mac-lan-ip>:8000
```

The backend must listen on `0.0.0.0` and the phone must be on the same Wi-Fi.
Connection errors show the address the app tried, and the home error screen
shows the active server.

Screens:

- `lib/features/auth` — sign in / sign up
- `lib/features/home` — saved rooms + photo picker
- `lib/features/mask_editor` — brush/eraser wall mask, exported at full size
- `lib/features/studio` — live luminance-preserving color preview + render
- `lib/features/result` — full-quality render, hold to compare, save/share

See [ARCHITECTURE.md](ARCHITECTURE.md) for the layering and BLoC rules.

## Tests

```bash
flutter analyze
flutter test
```
