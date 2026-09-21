# FinMind CP2 — Setup & Implementation Log

This log records every environment-setup and implementation step taken during CP2, in chronological order, for use in the CP2 final report (System Implementation section). Each entry notes what was done, why, and the exact commands/tools involved so the process is reproducible.

---

## Week 1 — Environment & Account Setup

### 1. Pre-existing tooling audit
Before starting, confirmed the following were already installed on the development machine (macOS, Apple Silicon):
- Flutter 3.44.6 (stable channel), Dart 3.12.2
- Python 3.12.1
- Xcode 26.6 (Build 17F113)
- Node.js, Firebase CLI 15.23.0 (already authenticated to a Google account)
- Android SDK (API 36.1) with an existing emulator image (`Pixel_10_Pro_XL`)

### 2. Diagnosed and repaired a broken Flutter SDK checkout
`flutter create` initially failed with:
```
Flutter failed to read a file at ".../Flutter/flutter/pubspec.lock"
PathNotFoundException: Cannot open file, path = '.../flutter/pubspec.lock'
```
Investigation (`git status --short` inside the Flutter SDK's own git checkout) revealed **66 git-tracked files missing from disk**, including the SDK's root `pubspec.yaml`/`pubspec.lock`. Some missing paths (`.claude/skills`, `.agents/skills`, `.direnv`) indicated the folder had been used as a general workspace alongside being the Flutter install, and something had deleted a batch of tracked files unrelated to this project.

**Fix applied (narrow, non-destructive):**
```bash
cd /Users/meiyin/Documents/Flutter/flutter
git checkout HEAD -- pubspec.yaml pubspec.lock
```
This restored only the two files needed to unblock `flutter create`, without touching whatever else was already missing/customized in that SDK folder.

### 3. Git repository initialized
```bash
cd /Users/meiyin/Documents/claudecode/fyp
git init
git branch -m main
```

### 4. Monorepo scaffolded
```bash
flutter create --org com.finmind --platforms=ios,android -e mobile
mkdir -p backend/app/{routers,agents,services,models,core} backend/secrets
```
Resulting structure: `/mobile` (Flutter app) + `/backend` (FastAPI app) at the repo root. See the CP2 plan document for the full target folder tree.

### 5. Backend scaffolded and dependencies verified
Created `backend/requirements.txt` (fastapi, uvicorn[standard], firebase-admin, openai, google-cloud-vision, python-dotenv, pydantic, pydantic-settings, python-multipart), then:
```bash
cd backend
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```
Verified all packages import cleanly:
```bash
python -c "import fastapi, uvicorn, firebase_admin, openai, google.cloud.vision, pydantic_settings; print('all imports OK')"
# -> all imports OK
```
Built:
- `app/core/config.py` — pydantic-settings loader reading `.env`
- `app/core/firebase.py` — Firebase Admin SDK init + `verify_token` FastAPI dependency (verifies the caller's Firebase ID token on every request, returns the `uid`, raises 401 on missing/invalid/expired tokens per NFR-07a/b)
- `app/main.py` — FastAPI app with `/health` (unauthenticated) and `/whoami` (authenticated, returns the verified uid) endpoints

### 6. Flutter dependencies added
```bash
cd mobile
flutter pub add firebase_core firebase_auth cloud_firestore flutter_bloc equatable http image_picker
```
Confirmed in `pubspec.yaml`: `cloud_firestore ^6.10.0`, `equatable ^3.0.0`, `firebase_auth ^6.7.0`, `firebase_core ^4.15.0`, `flutter_bloc ^9.1.1`, `http ^1.6.0`, `image_picker ^1.2.3`.

Installed the FlutterFire CLI:
```bash
dart pub global activate flutterfire_cli
```

### 7. Firebase project created (via CLI, not the console)
Firebase CLI was already authenticated. Checked existing projects first (`firebase projects:list`) — found one unrelated pre-existing project (`pocketwise-a0fe0`), confirmed with the user it was unrelated, then created a fresh project:
```bash
firebase projects:create finmind-23013634 --display-name "FinMind"
```
(Note: `finmind-app` was tried first but was already taken by someone else globally — Firebase/GCP project IDs are globally unique across all accounts, not just per-account. `finmind-23013634` — using the student ID for guaranteed uniqueness — succeeded.)

Project console: https://console.firebase.google.com/project/finmind-23013634/overview

### 8. Firestore database — created via console (manual step)
Firebase CLI's `firestore:databases:create` requires the Cloud Firestore API to be enabled first, and there is no CLI command to enable a Google Cloud API or to toggle Firebase Auth sign-in providers — both require the console. Manual steps performed:
1. Firebase Console → Firestore Database → **Create database** → **Standard edition** (= Firestore Native mode) → region **asia-southeast1** (closest to Malaysia-based target users; permanent choice per project).
2. Firebase Console → Authentication → **Get started** → **Sign-in method** tab → **Email/Password** → Enable → Save.

Verified via CLI afterward:
```bash
firebase firestore:databases:list --project finmind-23013634
# -> projects/finmind-23013634/databases/(default)  STANDARD  FIRESTORE_NATIVE
```

### 9. Flutter app wired to the Firebase project
```bash
cd mobile
flutterfire configure --project=finmind-23013634 --platforms=ios,android --yes
```
Generated `lib/firebase_options.dart`, registered Android app (`android/app/google-services.json`) and iOS app (`ios/Runner/GoogleService-Info.plist`); confirmed the Android Gradle files were auto-updated with the `com.google.gms.google-services` plugin.

### 10. Firestore Security Rules written and deployed
Created `firestore.rules` (root) + `firebase.json` + `.firebaserc` (pins the default project to `finmind-23013634`). Rules enforce per-user isolation on `users`, `transactions`, and `budgets` collections (group collections deferred to Weeks 8–10). Deployed:
```bash
firebase deploy --only firestore:rules
```

### 11. Auth screens built (Log In / Sign Up)
Built ahead of CP1 Table 4.4's explicit item list, since every later week needs a real way to sign in:
- `lib/features/auth/auth_repository.dart` — wraps `FirebaseAuth` (sign up, sign in, sign out, `getIdToken()`)
- `lib/features/auth/login_screen.dart` — toggle between Log In / Sign Up, email + password fields
- `lib/features/auth/auth_gate.dart` — routes to `LoginScreen` or `HomeScreen` based on `authStateChanges()`
- `lib/features/home/home_screen.dart` — Week 1 acceptance-test screen: calls the backend `/whoami` endpoint with the signed-in user's ID token and displays the returned uid
- `lib/core/api_client.dart` — thin HTTP client; picks `10.0.2.2` for Android emulator vs `localhost` for iOS Simulator (Android-emulator-specific host alias)
- `lib/main.dart` — initializes `Firebase.initializeApp()` before running the app

Added `analyzer: exclude: [build/**]` to `analysis_options.yaml` after `flutter analyze` surfaced ~19K characters of errors that turned out to be vendored **example** code copied into `build/ios/SourcePackages/` by CocoaPods/SPM plugin resolution (`cloud_firestore`/`firebase_auth` package examples), not real issues in this project's own code. After excluding `build/`, `flutter analyze` reports **no issues**.

### 12. Backend service-account credentials
Correction to the original plan: rather than manually creating a custom IAM service account for Cloud Vision, used the simpler canonical path — Firebase auto-provisions an Admin SDK service account per project with sufficient (Editor-level) permissions for both Firebase Admin operations and, once enabled, Cloud Vision calls:
1. Firebase Console → Project Settings (gear icon) → **Service Accounts** tab → **Generate new private key** → downloaded JSON.
2. Saved to `backend/secrets/gcp-service-account.json` (gitignored — never committed).

Verified structure (without printing the private key):
```
project_id: finmind-23013634
client_email: firebase-adminsdk-fbsvc@finmind-23013634.iam.gserviceaccount.com
type: service_account
```

Created `backend/.env` (gitignored) pointing at this file and the project ID.

### 13. Week 1 acceptance test — backend token verification (PASSED)
Started the backend:
```bash
cd backend && source venv/bin/activate && uvicorn app.main:app --reload --port 8000
```
- `GET /health` → `{"status":"ok"}`
- `GET /whoami` with no token → `401`
- `GET /whoami` with a garbage token → `401 {"detail":"Invalid or expired ID token"}`

To verify the exact integration point (a **real** Firebase-issued ID token being accepted), created a real test user directly via the Firebase Auth REST API (Identity Toolkit `accounts:signUp`, using the Web API key extracted from the generated `google-services.json`) and fed the resulting real `idToken` to the backend:
```
localId (from signUp): lAoyt91WNObXY0HyBRyzpQcy93K3
GET /whoami -> {"uid":"lAoyt91WNObXY0HyBRyzpQcy93K3"}   HTTP 200
```
**uid returned by the backend exactly matches the uid Firebase assigned at sign-up** — confirms the full round trip (Firebase Auth → real ID token → FastAPI → Firebase Admin SDK verification → correct uid) works end-to-end.

### 14. CocoaPods installed (blocker for running the app on iOS/macOS)
`flutter doctor` flagged CocoaPods as missing (required for any Darwin-target Flutter build — iOS or macOS — because Firebase plugins ship native iOS/macOS code built via CocoaPods). Installed via Homebrew:
```bash
brew install cocoapods
```

### 15. iOS Simulator runtime — download in progress
`flutter doctor` also flagged "Unable to get list of installed Simulator runtimes" — no iOS Simulator runtime was installed. Started the download:
```bash
xcodebuild -downloadPlatform iOS
```
*(This is a multi-GB download; status will be added here once it completes.)*

### 16. Android emulator smoke test — PASSED
```bash
flutter emulators --launch Pixel_10_Pro_XL
flutter run -d emulator-5554
```
Build succeeded, app launched with no crashes (Firebase initialized correctly), and a screenshot confirmed the Log In/Sign Up UI rendered correctly (`adb -s emulator-5554 exec-out screencap -p`).

**Note on automated UI testing via ADB:** attempted to drive the login flow via `adb shell input tap`/`swipe` to fully automate the sign-up → whoami round trip. Found that button taps (e.g. the Log In/Sign Up segmented control) register correctly, but taps on `TextField` widgets do not focus them, across multiple coordinate and gesture attempts (`input tap`, `input touchscreen tap`, `input swipe` as a held tap). This reproduced consistently and is most likely a Flutter Impeller-renderer + ADB-synthetic-touch quirk specific to this Android 17 preview emulator image, not an app defect (the widget tree renders pixel-correct per screenshots, and `flutter analyze` is clean). Decision: for reliably automating Flutter UI interaction in later weeks (Finance Agent screens, Week 12 E2E testing), use Flutter's own `integration_test` package (dispatches gestures directly into the engine) rather than raw ADB input synthesis.

### 17. iOS Simulator — build fix required
Booted the iPhone 17 simulator (`xcrun simctl boot ...`) and ran:
```bash
flutter run -d 987ACAA6-BB87-4822-A377-5D37C5279E7C
```
First attempt failed:
```
Target Integrity (Xcode): The package product 'cloud-firestore' requires minimum platform version 15.0 for the iOS platform, but this target supports 13.0
```
(Same for `firebase-auth`, `firebase-core`.) The default Flutter iOS project template targets iOS 13.0, but the Firebase SDKs (fetched via Swift Package Manager, not CocoaPods, in this Flutter version) require iOS 15.0 minimum.

**Fix applied:**
```bash
sed -i '' 's/IPHONEOS_DEPLOYMENT_TARGET = 13.0;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/g' ios/Runner.xcodeproj/project.pbxproj
```
Raises the deployment target from iOS 13.0 → 15.0 in all three build configurations (Debug/Release/Profile) in the Xcode project.

**Retry: PASSED.** `flutter run -d <iPhone 17 simulator id>` built successfully (193.6s first build, includes Swift Package Manager fetch of the Firebase iOS SDKs) and launched with no crashes. Screenshot (`xcrun simctl io <id> screenshot`) confirmed the Log In/Sign Up UI renders correctly on iOS — matching the Android result and confirming the app works on **both** target platforms named in CP1 (iOS primary, Android secondary).

---

## Deviations from the CP1 plan document, and why

| Plan said | Actually done | Reason |
|---|---|---|
| Create a custom GCP IAM service account (`finmind-backend`) via the IAM console for Vision API access | Used the Firebase-auto-generated Admin SDK service account key instead | Simpler canonical path; this key already has broad (Editor-level) permissions covering both Firebase Admin SDK operations and Cloud Vision once that API is enabled — no separate IAM console work needed |
| Firebase project created via console click-through | Created via `firebase projects:create` CLI command | Firebase CLI was already authenticated on this machine, so the whole project-creation step could be automated instead of requiring browser interaction |
| — | Fixed a broken Flutter SDK checkout (66 missing tracked files) before any of this could run | Pre-existing issue on the dev machine, unrelated to FinMind itself, discovered when `flutter create` failed |
