# iOS deployment with Codemagic

## Configuration

The `ios-testflight` workflow builds on a macOS M2 machine using Flutter 3.24.5 and Xcode 26.0. It installs the locked dependencies and CocoaPods, analyzes the project, runs the complete test suite, applies the App Store provisioning profile, and builds a signed release IPA. Publishing uploads to App Store Connect and requests TestFlight processing. App Store release submission is disabled.

The bundle identifier is `com.wmapp.wmApp`. Register this exact identifier or update both the Runner configurations in `ios/Runner.xcodeproj/project.pbxproj` and `codemagic.yaml` to an identifier you own. The version is taken from `pubspec.yaml` and the CI build number from `CM_BUILD_NUMBER`. Ensure the resulting number is greater than any previously uploaded build for that version. Adjust the workflow if the app already has a higher build number.

The workflow references the Codemagic Apple Developer Portal integration named `codemagic`. Use that exact integration name or update the YAML to match yours. No credentials belong in the repository.

## Apple and Codemagic setup

1. Enroll in the Apple Developer Program and ensure your agreements are current.
2. In Apple Developer Certificates, Identifiers & Profiles, register an explicit App ID matching the bundle identifier.
3. In App Store Connect, create a new iOS app record with that bundle identifier, a name, SKU and primary language.
4. In App Store Connect, create a team API key with permissions sufficient for app management, signing and upload. Record its Key ID and Issuer ID and securely retain the downloaded private `.p8` file. Apple only allows downloading it once.
5. In Codemagic team settings, configure the Apple Developer Portal integration with the key name `codemagic`, Issuer ID, Key ID and private key. Store secrets only in Codemagic. Configure an Apple Distribution certificate with its private key and an App Store provisioning profile matching the App ID. Codemagic can create or fetch compatible signing files when the integration has permission. If using an existing certificate, its private key must also be available to Codemagic.
6. Connect the GitHub repository to Codemagic. Commit and push the reviewed project files yourself. In Codemagic select the app, choose the branch containing `codemagic.yaml`, select `WM_APP iOS TestFlight`, and start a new build.
7. Inspect the build and publishing logs. If signing or upload fails, check the integration permissions, certificate/private key, profile, bundle ID and build number. If Flutter 3.24.5 fails with Xcode 26, retain the logs and assess the smallest compatible Flutter upgrade before changing the SDK or dependencies.

## Install on iPhone

After Apple processes the upload, open the app's TestFlight tab in App Store Connect. Add your Apple account as an internal tester with access to the app and assign the build to an internal testing group. Complete export compliance questions if prompted. Install Apple's TestFlight app on the iPhone, accept the invitation or open the available build in TestFlight, then tap Install. External testers require a separate group and may require beta review.

On the device, verify first-run setup, camera permission and barcode scanning, sale and purchase persistence across restarts, cash and receipt totals, PDF printing and sharing, and backup export/import using disposable test data. Keep a verified backup before testing restore. TestFlight installation and device acceptance remain pending until a signed macOS build and Apple processing succeed.

## Platform checks

The native database uses Drift and SQLite in the application documents directory. File Picker handles manual backup import and export. Secure storage uses iOS Keychain. Mobile Scanner uses AVFoundation and the camera usage description in `Info.plist`. Printing and Share Plus provide native PDF actions. Path Provider and URL Launcher supply file paths and external links. The app includes an icon catalog and launch storyboard. Plugin registration and actual device behavior require macOS and device verification.

The locked iOS plugin implementations are file_picker 8.0.3,
flutter_secure_storage 9.2.4, mobile_scanner 5.2.3, path_provider_foundation
2.4.1, printing 5.13.1, share_plus 9.0.0, sqlite3_flutter_libs 0.5.42
and url_launcher_ios 6.3.3. Their local podspecs target iOS 12 or lower.
The remaining application packages provide Dart or Flutter functionality.
The iOS picker accepts document types before checking the backup extension,
since iOS may not recognize the custom extension. Receipt sharing supplies
the share button's position for iPad popovers.

## Windows verification

The following commands were run during preparation.

~~~powershell
git status --short
git diff --stat
git diff --check
flutter pub get
flutter pub get --enforce-lockfile
dart format lib/features/receipts/providers/receipt_pdf_actions_provider.dart lib/features/receipts/presentation/receipt_detail_screen.dart test/receipt_detail_screen_test.dart
dart format lib/features/receipts/presentation/receipt_detail_screen.dart test/receipt_detail_screen_test.dart
dart format lib/core/providers/backup_file_adapter_io.dart
dart format test/backup_file_adapter_ios_test.dart
flutter analyze --no-pub
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub --reporter expanded
flutter test --no-pub test/backup_file_adapter_ios_test.dart --reporter expanded
~~~

The full suite passed 389 tests before the three new focused backup tests
passed separately. Analysis reports 20 existing info-level findings.
The YAML was parsed locally with Dart and its key settings checked. Native
compilation, signing, CocoaPods installation and TestFlight upload remain
unverified on macOS.

See [Apple SDK requirements](https://developer.apple.com/support/upcoming-requirements/) and [Codemagic publishing documentation](https://docs.codemagic.io/yaml-publishing/app-store-connect/).
