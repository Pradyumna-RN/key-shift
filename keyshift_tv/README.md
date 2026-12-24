# KeyShift TV

Android TV remote-button remapper. Separate app from the phone KeyShift app:

| | Phone app | TV app (this folder) |
|---|---|---|
| Package | `com.example.power_remapper_app_new` | `com.example.keyshift_tv` |
| Label | KeyShift | KeyShift TV |
| Project | repository root | `keyshift_tv/` |

KeyShift TV has its own leanback launcher entry, TV banner, landscape D-pad UI
and TV-only action catalog. It does not request any phone permissions and has
no phone-only actions.

## Features

- **Android TV compatible** — `LEANBACK_LAUNCHER` entry, 640×360 TV banner,
  touchscreen not required, landscape, `WAKE_LOCK` only.
- **D-pad first UI** — every control has a visible lime focus ring; OK/Select
  activates, D-pad moves, Back cancels. No touch required.
- **Remap remote buttons** — capture a button straight from the remote, or
  pick one from the built-in list of common TV remote keys.
- **Press and Long press triggers** — a single button can have both; the long
  press threshold is 0.5 s.
- **20 TV-compatible actions** — navigation, volume, media transport, open an
  installed app, TV settings, screenshot, sleep/wake, show a message, or block
  a button ("Do nothing").
- **Pass-through by default** — only enabled mappings for the button you press
  are consumed. Everything else reaches the TV untouched.
- **Safe inside the app** — while the KeyShift TV screen is open, or listening
  is paused, all remote keys keep their normal behaviour so you can always
  navigate.
- **Test action** — run the selected action from the editor before saving.
- **Diagnostics** — shows service state, last remote button, last action and
  trigger count.

### Starter mappings

On first launch two rarely used TV buttons are mapped so the home screen is not
empty:

- **Menu → TV settings**
- **Guide → Home**

Disable or delete them from the home screen if you don't want them.

## Install / build

Requires Flutter 3.44+ and an Android SDK.

```powershell
cd keyshift_tv
flutter pub get
flutter build apk --release
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

The release build currently signs with the local debug keystore (Flutter
template default). Add your own release keystore before distributing; never
commit keystores or `key.properties`.

## First run

1. Open **KeyShift TV** from the Android TV launcher (or Apps row).
2. Select **Enable service** on the home screen and turn on **KeyShift TV** in
   the system Accessibility settings.
3. Return to KeyShift TV. The status card shows **Active**.
4. Select **New mapping**:
   - **Capture remote button** — press the button you want to remap within
     10 seconds. Capture consumes the next remote key; if nothing is pressed it
     cancels itself and disarms.
   - Or use **Choose from button list**.
   - Choose **Press** or **Long press**, then pick an action.
   - For **Open an app**, choose an installed app from the list.
   - For **Show a message**, type a message or tap one of the quick phrases.
   - Optionally **Test action**, then **Save mapping**.
5. Use **Pause listening** in the sidebar to temporarily restore every button
   without deleting mappings.

## How triggers behave

- A button with only a **Press** mapping fires immediately on key down.
- If the same button also has a **Long press** mapping, the long action fires
  after ~0.5 s of holding; a short press fires the Press action on release.
- A button with only a **Long press** mapping takes over the button: holding
  runs the action, a short press is consumed and does nothing.
- Unmapped buttons (or mappings that are toggled off) return `false` from the
  accessibility service, so Android delivers them normally.
- While the KeyShift TV activity is resumed, all keys pass through so the app
  itself is fully navigable. Leaving the app re-enables remapping.

## TV-compatible actions

Action ids are shared between `lib/models/tv_action_catalog.dart` and
`android/.../TvActionExecutor.kt`.

| Group | Action | ID | Notes |
|---|---|---|---|
| Navigation | Back | `go_back` | Global action |
| Navigation | Home | `go_home` | Global action |
| Navigation | Recent apps | `open_recents` | Global action |
| Volume | Volume up / down | `volume_up`, `volume_down` | Media stream, shows system UI |
| Volume | Mute / unmute | `toggle_mute` | Media stream |
| Media | Play / Pause | `media_play_pause` | `AudioManager.dispatchMediaKeyEvent` |
| Media | Play, Pause, Stop | `media_play`, `media_pause`, `media_stop` | Media key dispatch |
| Media | Next, Previous | `media_next`, `media_previous` | Media key dispatch |
| Media | Rewind, Fast forward | `media_rewind`, `media_fast_forward` | Media key dispatch |
| Apps | Open an app | `launch_app` | Uses leanback launch intent, then launcher intent; param = package |
| Apps | TV settings | `open_settings` | Opens system settings |
| System | Take screenshot | `screenshot` | Global action, Android 9 (API 28)+ only |
| System | Sleep / Wake | `sleep_device` | Lock-screen global action when awake, wakelock wake when off; varies by TV |
| System | Show a message | `show_message` | Toast; param = message |
| Other | Do nothing | `do_nothing` | Consumes the button, runs nothing |

### Adding more actions later

1. Add a `TvActionDef` in `lib/models/tv_action_catalog.dart` (id, label,
   group, description, icon; use `needsApp` or `needsMessage` if it takes a
   parameter).
2. Add the matching branch in `TvActionExecutor.runAction()` in
   `android/app/src/main/kotlin/com/example/keyshift_tv/TvActionExecutor.kt`.
3. If it takes a new kind of parameter, add the editor control in
   `lib/screens/tv_editor_screen.dart`.
4. Update the expected id set in `test/widget_test.dart`, then run
   `flutter analyze` and `flutter test`.

The action picker and home cards are generated from the catalog, so no other
UI wiring is needed.

## Permissions and privacy

- `android.permission.WAKE_LOCK` — only for the **Sleep / Wake** action. The
  merged release manifest also contains AndroidX's auto-generated
  `com.example.keyshift_tv.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (a
  self-scoped component permission, not a runtime permission).
- No `INTERNET`, no `SYSTEM_ALERT_WINDOW`, no `QUERY_ALL_PACKAGES`, no
  notifications, no storage permissions.
- Installed apps are queried through `<queries>` limited to `MAIN` /
  `LAUNCHER` and `MAIN` / `LEANBACK_LAUNCHER` activities.
- The accessibility service requests only key-event filtering
  (`canRequestFilterKeyEvents`, `flagRequestFilterKeyEvents`). It does not read
  screen content, window text, or perform gestures; it only intercepts mapped
  remote key events and uses a minimal window-state event subscription that it
  ignores.

## Project layout

```
keyshift_tv/
├─ lib/
│  ├─ main.dart                     app entry, TV theme + text scaling clamp
│  ├─ models/
│  │  ├─ tv_models.dart             mapping/status/app models + JSON shape
│  │  └─ tv_action_catalog.dart     20 TV actions + remote key list
│  ├─ services/tv_bridge.dart       MethodChannel API + TvController
│  ├─ screens/
│  │  ├─ tv_home_screen.dart        sidebar, status, mapping cards, banners
│  │  └─ tv_editor_screen.dart      capture overlay, pickers, trigger, test/save
│  ├─ widgets/
│  │  ├─ tv_focusable.dart          focus-ring primitives (button/toggle/panel)
│  │  └─ tv_dialogs.dart            action, key, app, confirm, diagnostics
│  └─ theme/tv_theme.dart           KeyShift v2 palette (TV sizes)
├─ test/widget_test.dart            11 tests (catalog, JSON, UI flows)
└─ android/app/src/main/
   ├─ AndroidManifest.xml           leanback launcher, banner, WAKE_LOCK, service
   ├─ res/xml/accessibility_service_config.xml
   ├─ res/drawable-xhdpi/tv_banner.png
   └─ kotlin/com/example/keyshift_tv/
      ├─ MainActivity.kt            method channel, status, app list, settings
      ├─ TvMappingStore.kt          prefs, defaults, runtime/capture state
      ├─ TvAccessibilityService.kt  key filter, press/long-press, capture
      └─ TvActionExecutor.kt        TV action implementations
```

Method channel: `com.example.keyshift_tv/control` with `getStatus`,
`getMappings`, `saveMappings`, `setPaused`, `openAccessibilitySettings`,
`setKeyCapture`, `getInstalledApps`, `testAction`, and the native → Dart
callback `onKeyCaptured`.

## Verification

- `flutter analyze` — clean.
- `flutter test` — 11/11 passing, including TV logical size 960×540.
- `flutter build apk --release` — builds `app-release.apk` (46.2 MB).
- Merged manifest verified with `aapt2 dump badging`: package
  `com.example.keyshift_tv`, label `KeyShift TV`, `leanback-launchable-activity`
  present, banner present, touchscreen/leanback features not required,
  `WAKE_LOCK` only.

**Not yet verified on real Android TV hardware** — no TV device or emulator was
connected while building this. Please test on your TV and report which remote
buttons capture and whether all actions work on your device.

## Known limitations

- TV remote buttons vary. Dedicated app buttons (for example Netflix, YouTube
  or Assistant) on many remotes are sent as app intents rather than standard
  key events and cannot be captured or remapped through accessibility key
  filtering. The capture flow shows exactly which buttons your remote sends as
  keys.
- Some global actions depend on the TV vendor. `screenshot` needs Android 9+;
  `sleep_device`, `open_recents` and `go_home` may behave differently across
  Google TV / Android TV skins.
- D-pad key-injection actions (for example "press D-pad Down") are not included
  yet: Android exposes `GLOBAL_ACTION_DPAD_*` only on API 33+ and general key
  injection needs a signature-level permission. They can be added later with
  version-gated support if you want them.
- Launching apps from the accessibility service relies on the accessibility
  service's background-activity-start exemption; a few heavily customized TV
  ROMs may block it.
- Release APK is signed with the debug keystore until a proper release keystore
  is configured.
