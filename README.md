# Wallhue

Android-first app that repaints the walls in photos of your own room — no
furniture moved, no full-room restyle, no subscription.

- `backend/` — FastAPI + SQLite + Pillow/numpy renderer
- `mobile/` — Flutter app

## How it works

1. Sign in or create an account.
2. Pick a photo of your room.
3. Brush over the walls you want to change.
4. Pick a paint color and see it instantly on the phone.
5. Render at full resolution on the backend, then save or share.

The renderer keeps each wall pixel's original luminance — shadows, highlights,
and surface texture — and replaces only its hue and saturation. That is what
makes the new paint look like it belongs in the room.

## Quick start

### 1. Backend

```bash
cd backend
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
python -m scripts.manage_user create admin@example.com --admin
uvicorn app.main:app --reload --reload-dir app --reload-dir tests \
  --host 0.0.0.0 --port 8000
```

Check http://localhost:8000/health and open http://localhost:8000/docs for the
interactive API. See [`backend/README.md`](backend/README.md) for the auth flow,
roles, rate limits, and admin endpoints.

The backend requires a Bearer token for projects, renders, and media. The
Flutter app signs in against `/api/auth/*`, stores the token pair securely, and
attaches the access token (with refresh rotation) to every protected call.

### 2. App

```bash
cd mobile
flutter pub get
flutter run
```

The app picks a reachable backend automatically. On Android it probes
`http://10.0.2.2:8000` (the emulator's route to the host),
`http://127.0.0.1:8000` (when `adb reverse tcp:8000 tcp:8000` is active), and
the LAN fallback in `mobile/lib/network/api_config.dart`, preferring them in
that order. iOS uses `http://127.0.0.1:8000`.

**Physical phone:** no flag is needed when the phone and the Mac are on the
same Wi-Fi and the LAN fallback is current. If the Mac's address changes, pass
the new address at build time:

```bash
flutter run --dart-define=API_BASE=http://192.168.1.20:8000
# or only change the auto-probe fallback:
flutter run --dart-define=LAN_BASE=http://192.168.1.20:8000
```

The backend must be running with `--host 0.0.0.0`. Connection errors include
the attempted address, and the home error screen shows the active server.

### Build an APK

```bash
cd mobile
flutter build apk --debug
```

The APK lands in `mobile/build/app/outputs/flutter-apk/app-debug.apk`. Release
signing is still on the debug key (see `android/app/build.gradle.kts`).

## Tests

```bash
cd backend && .venv/bin/pytest          # 39 auth/API/security/renderer tests
cd mobile && flutter analyze && flutter test
```

## Dev helpers (backend only)

```bash
# rough mask from one or more seed points (fast, brittle on gradient walls)
python -m scripts.quick_mask samples/room.jpg --seed 0.5 0.4 --tolerance 60

# SegFormer-B0 wall segmentation (downloads a ~15 MB ONNX model on first use)
python -m scripts.auto_mask samples/room.jpg --seed 0.35 0.38

# render a color or texture from the command line
python -m scripts.render_demo samples/room.jpg samples/room_mask.png --color "#7C8F6B"
```

These helpers are for development only; the app uses hand-painted masks.


## Layout

```
backend/
  app/
    routers/        # auth, admin, projects, renders, media, textures
    services/       # security, rate_limit, storage, renderer, texture manifest
  assets/textures/  # seamless tile assets + manifest.json
  media/            # runtime uploads/renders (gitignored)
  samples/          # local test photos (gitignored)
  scripts/          # admin CLI + dev-only mask/render helpers
  tests/
mobile/
  lib/
    bloc/           # auth, projects, mask editor, studio, result
    core/           # image helpers, palette, theme
    models/         # Project, RenderJob, auth API models
    network/        # Dio client, base-URL discovery, token store/interceptor
    repositories/   # auth + project/media repositories and error mapping
    services/       # photo picker and save/share platform boundaries
    features/       # auth, home, mask_editor, studio, result
  test/
```

See [`mobile/ARCHITECTURE.md`](mobile/ARCHITECTURE.md) for the mobile layering
and BLoC rules.
