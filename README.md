# KeyShift
Power and volume button shortcut remapper.

## Overview

KeyShift remaps power and volume buttons to trigger custom actions on Android devices.
The project consists of two separate apps:

- **Phone app** (`com.example.power_remapper_app_new`): For handheld Android phones
- **TV app** (`com.example.keyshift_tv`): For Android TV boxes and shields

This README covers the **phone app**. See the `keyshift_tv/` directory for TV-specific notes.

## Phone App (`com.example.power_remapper_app_new`)

### Features

- **Button shortcut remapping**: Remap power key, volume up/down, and chords to trigger actions
- **Trigger modes**: Single press, Double press, Long press, Short together, In sequence
- **Ringer cycle**: Cycles Ring → Vibrate → Silent (3 modes) via `cycle_ringer` action
- **Connected-device recording**: Record actions from Bluetooth/gamepad devices via `InputManager`
- **24 new key constants**: BUTTON_A/B/X/Y, DPAD directions, media keys, and more
- **Accessibility service**: Accessibility service for intercepting hardware key events
- **Power chord handling**: Vol+Power chord detection, Vivo power menu dismissal, OriginOS sequence vs chord disambiguation
- **Locked-screen support**: Volume gestures pass through when screen is off; POWER consumed only when needed
- **Shortcut editor**: UI for creating, editing, and deleting shortcuts with per-action assignments
- **Trigger rename visible**: Shortcut name displays first on home screen (falls back to action summary)

### Permissions (minimal - only what's needed)

The phone app requests only runtime permissions that are actually used:

- `android.permission.WAKE_LOCK` - Keep device awake during actions
- `android.permission.VIBRATE` - Vibrate feedback on shortcut success
- `android.permission.MODIFY_AUDIO_SETTINGS` - Change ringer mode

**No** `QUERY_ALL_PACKAGES`, overlay camera, or internet permissions are requested.

### Build Information

- **Last release APK**: `build\app\outputs\flutter-apk\app-release.apk` (48.5 MB, built 24-12-2026)
- **Git commit**: `59575f4` - "Fix locked-screen trigger handling and power sequence detection"
- **Branch**: `main`; pushed to `origin` = `https://github.com/Pradyumna-RN/key-shift.git`
- **Compilation**: `flutter analyze` clean; release Kotlin compile passed
- **Unit tests**: `flutter test` 4/4 passed; classifier tests 10/10 passed (manual kotlinc)

### What's Included in the Release Build

| Feature | Status |
|---|---|
| Ringer cycle (Ring→Vibrate→Silent) | ✅ Working |
| Accessibility status check (preserves last known state on channel error) | ✅ Fixed |
| Trigger rename visible in home list | ✅ Fixed |
| Connected-device button grid/recording | ✅ Added |
| Volume chord/sequence handling | ✅ Fixed |
| Locked-screen trigger behavior | ✅ Fixed |
| Circle-to-Search integration | ✅ Present in Dart but missing from Kotlin picker (known) |
| Flutter analyze | ✅ Clean |
| Unit tests | ✅ 4/4 passed |

### What Requires a Real Device

| Feature | Why ADB needed |
|---|---|
| Ringer cycle runtime behavior | `AudioManager` on actual device |
| Accessibility service enable/disable | `Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES` |
| Connected-device button detection | `InputManager` needs paired/connected device |
| Locked-screen/sequence behavior | Screen-off/locked state (Vivo/OriginOS specific) |
| Double-press trigger (TV) | TV hardware required |
| ADB-dependent actions | `clean_all_apps_cache`, `restart_adb_service`, `reboot`, `power_off` |

### What Works in Emulator (no device needed)

- Flutter widget tests (`flutter test` — 4/4 pass)
- Flutter analyze (clean)
- Release APK build (present at path above)
- Static code verification

### What This App Does NOT Do

- Does NOT request `QUERY_ALL_PACKAGES` or internet access
- Does NOT commit `key.jks`/secrets/build artifacts (per requirements)
- TV-specific features (double_press trigger, TV mappings) live in the separate `keyshift_tv/` repo

### Directory Structure (Phone App)

```
C:\Users\prady\trigger\
├── android/              # Android Kotlin source
│   └── app/
│       └── src/main/
│           └── kotlin/com/example/power_remapper_app_new/
├── lib/                  # Dart/Flutter source
│   ├── main.dart         # Flutter app entry point
│   ├── models/           # ShortcutConfig, action catalog
│   └── widgets/          # Home screen, editor, components
├── build/                # Generated build outputs
├── test/                 # Flutter unit tests
└── keyshift_tv/          # SEPARATE TV app repo (not touched by phone work)
```

### Development

- **Adding a new action**: Add definition in `lib/models/action_catalog.dart` AND matching branch in `android/.../ActionExecutor.kt`
- **Adding a new trigger mode**: Update `ShortcutModes` in `ShortcutStore.kt` and handler in `PowerButtonAccessibilityService.kt`
- **Building release APK**: `flutter build apk --release` from project root
- **Installing on phone**: `adb install -r build\app\outputs\flutter-apk\app-release.apk`

### Separate TV App

The TV version (`keyshift_tv/`) is a **completely separate app** with its own package (`com.example.keyshift_tv`), UI, and features:
- Double-press trigger mode
- TV-specific action catalog (20+ actions)
- Leanback/TV UI
- Different permissions (WAKE_LOCK only)
- Commit `6960b37` on its own main branch

Phone and TV work should not overlap — changes to one should not affect the other.

### Known Issues / TODOs

- `circle_to_search` present in Dart `action_catalog.dart` but missing from Kotlin `ActionCatalog.kt` picker list
- Some TV-only actions (reboot, power_off, AFR tools) are best-effort and require root/ADB
- `force_stop_foreground_app` reports it needs system privileges (cannot reliably identify/kill foreground app)
- On some devices, `change_screen_orientation` may write `Settings.System.USER_ROTATION` unsupported

---
*For TV app details, see `keyshift_tv/README.md` or the `keyshift_tv/` directory.*