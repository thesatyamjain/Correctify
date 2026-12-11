# Correctify

**Private, paywall-free Android writing assistant powered by on-device AI.**

Correctify proofreads, fixes grammar, and refines tone locally on your phone with zero cloud servers, zero accounts, and zero subscriptions.

## Features

- **System-Wide In-Place Replacement (`PROCESS_TEXT`):** Select text in any Android app → tap **Correct with Correctify** → replace directly in place.
- **Live Floating Assistant (`AccessibilityService`):** Optional draggable tap-to-fix pill across WhatsApp, Gmail, and other apps without switching keyboards.
- **Dual Local Engine:** Runs **Google MediaPipe GenAI (`Gemma 2B int4`)** on-device, with an instant zero-latency offline rules engine as fallback.
- **All 4 Tone Modes Unlocked:** Grammar & Spelling, Executive / Formal, Concise & Punchy, and Friendly & Natural.
- **Visual Diff Comparison:** Word-level LCS diff with `+added` / `-removed` counts before applying changes.
- **Light & Dark Themes:** Adaptive Material 3 / Apple-HIG-inspired UI.

## Architecture

- `lib/` — Flutter UI, semantic light/dark themes ([`app_theme.dart`](lib/theme/app_theme.dart)), diff view ([`diff_view.dart`](lib/widgets/diff_view.dart)), and dual-engine services (`ProofreadingEngine`, `ModelManager`, `LlmChannel`).
- `android/app/src/main/kotlin/com/correctify/app/correctify/`:
  - `MainActivity.kt` — `PROCESS_TEXT` / `SEND` intent handler and `com.correctify.app/llm` `MethodChannel`.
  - `LlmEngineHolder.kt` — Process-wide singleton sharing one `LlmInference` instance across the app and overlay service.
  - `CorrectifyAccessibilityService.kt` — `TYPE_ACCESSIBILITY_OVERLAY` floating pill and `ACTION_SET_TEXT` replacer.

## Getting Started

### Prerequisites

- Flutter SDK (`>= 3.11`)
- Android SDK (API 35, `minSdk` 24, `arm64-v8a` device)

### Build & Test

```bash
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release --target-platform android-arm64
```

### Release Signing (Optional)

By default, release builds fall back to debug signing if `android/key.properties` is absent. For Play Store or production signing, create `android/key.properties` (git-ignored):

```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=YOUR_KEY_ALIAS
storeFile=../keystore.jks
```

## Sideloading & Accessibility Note

Sideloaded APKs that declare `AccessibilityService` require enabling **Allow restricted settings** in **Settings → Apps → Correctify → ⋮** on Android 13+. During development, install via `adb install -r build/app/outputs/flutter-apk/app-release.apk`.

## License

MIT — see [LICENSE](LICENSE).
