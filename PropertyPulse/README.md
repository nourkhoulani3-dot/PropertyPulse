# PropertyPulse

A Flutter and Firebase marketplace for first-time homebuyers. Browse and compare homes, message the seller, or request a viewing. Sellers manage listing drafts, photos, and viewing times. A Firestore transaction keeps two buyers from reserving the same slot.

CSC 4360 Mobile App Development · Nour Khoulani and Bryce Leidgertwood

## Run the demo locally

Install Flutter, Node.js 22, Java 21 or newer, and the Firebase CLI. Use Chrome or set up Android Studio and an Android virtual device. Run the commands from the repository root.

1. Run `flutter pub get` and `npm --prefix functions ci`.
2. Start Firebase with `firebase emulators:start --project demo-propertypulse --only auth,firestore,functions,storage`.
3. Open another terminal and run `node functions/emulator-smoke.js --seed-only`. This seeds fictional listings, accounts, and upcoming slots on the local emulators.
4. Run `flutter run -d chrome` for Chrome or `flutter run -d <android-emulator-id>` for Android. The default emulator address is 127.0.0.1 for Chrome and 10.0.2.2 for Android virtual devices.
5. Sign in with `buyer@propertypulse.test`, `buyer2@propertypulse.test`, or `seller@propertypulse.test`. The local-only password for each account is `PropertyPulseDemo26!`.

If the Functions Emulator cannot open its Unix socket, start Auth, Firestore, and Storage with `firebase emulators:exec --project demo-propertypulse --only auth,firestore,storage "node functions/local-callables.js"`. The direct HTTP transport runs Firebase's callable handlers but does not run Firestore background triggers. In-app notices still write through Firestore. Keep these services local.

## Prepare a connected production build

1. Create a Firebase project with billing approved by the project owner. Enable Email/Password sign-in, Firestore, Cloud Storage, and Analytics. Register the Android app using package ID `com.propertypulse.propertypulse`. To use the web target, register a separate web app and supply its app ID and API key.
2. Copy `config/firebase.example.json` to the ignored `config/firebase.local.json` and replace the placeholders using the Firebase console. The file contains client configuration. Service account credentials, private keys and signing secrets do not belong in Git.
3. Use `flutterfire configure` for Android to configure Crashlytics and Google services. Preserve the Dart configuration supplied via `--dart-define-from-file`. The production Gradle setup needs the Crashlytics plugin and Android Google Services config. Follow Firebase's Crashlytics for Flutter setup guide and verify a test crash in the intended Firebase project.
4. Run `firebase deploy --project <your-project-id> --only firestore,storage,functions`. Wait for Firestore indexes to finish building, deploy Remote Config flag `similar_homes_enabled` with default true, and test Auth, Storage, Functions, notifications, and Analytics/Crashlytics in the console.
5. Run `flutter build apk --release --dart-define-from-file=config/firebase.local.json`. Start with test accounts and fictional listing information. Configure your own release signing if required. The generated Flutter template uses debug signing for course sideloading.

Use `flutter build apk --release` without Firebase values for the **local-emulator APK**. It only works when a compatible Emulator Suite is running. For a physical Android device connected over USB, use `adb reverse tcp:<port> tcp:<port>` for ports 9099, 8080, 5001, and 9199, and build with `--dart-define=EMULATOR_HOST=127.0.0.1`.

Keep the Firebase logs and emulator mode visible during the demo. Emulator results do not establish that production indexes, push delivery, Remote Config, Analytics, or Crashlytics are live.

## Evidence and source map

- `flutter analyze --no-fatal-infos` checks the client. `flutter test` covers the search form and zero-result recovery.
- `npm --prefix functions test` verifies booking state transitions and the comparable ranker's edge cases.
- `node functions/emulator-smoke.js` exercises real connected Auth and Firestore emulators and the callable booking, messaging and ranking handlers. It resets a single demo viewing slot at startup.
- `npm --prefix functions run evaluate` compares the proposed weighted similarity score with the price-and-distance baseline on the same fictional scenarios. Precision at three indicates the fraction of the three results labeled relevant. Report fallback cases separately, and do not generalize the fixture results to real listings.
- [Architecture and security](docs/ARCHITECTURE.md), [demo checklist and recording plan](docs/DEMO.md), and [AI usage](AI_Usage_Log.md)

[Presentation deck](docs/PropertyPulse_Presentation.pptx) · [Editable UML](docs/PropertyPulse_UML.drawio) · [Emulator evidence](docs/EMULATOR_RESULTS.txt) · [Ranking output](docs/RANKING_RESULTS.json)
