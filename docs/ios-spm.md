# iOS dependency integration (Swift Package Manager)

This project uses Swift Package Manager for iOS plugins (`flutter.config.enable-swift-package-manager: true` in `pubspec.yaml`).

Flutter 3.50 places `firebase_core` where Crashlytics looks for it. The plugins this app uses each ship a `Package.swift`: `firebase_core`, `firebase_crashlytics`, `google_mobile_ads`, `mobile_scanner`, `permission_handler_apple`, `shared_preferences_foundation`, `url_launcher_ios`, and `webview_flutter_wkwebview`.

Firebase’s iOS SDK comes from the Swift package at 13.2.0. CocoaPods stopped receiving new Firebase iOS releases in October 2026.

## Permissions

`permission_handler_apple` turns a permission on when `Info.plist` has the matching usage string. This app has:

- `NSCameraUsageDescription` so the QR scanner can use the camera
- `NSUserTrackingUsageDescription` so ads can request tracking

## Setup

1. From the repo root: `flutter pub get`
2. Build or run the iOS app. Flutter writes the generated Swift package under `ios/Flutter/ephemeral`.
3. Open `ios/Runner.xcworkspace`

## url_launcher_ios

`url_launcher_ios` 6.4.2 omits the CocoaPods source tree. The app still pins 6.4.1. That pin is unused while Swift packages are the only iOS integration. Version 6.4.1 already has a `Package.swift`.

## Ads app ids

`ios/Flutter/Debug.xcconfig` and `ios/Flutter/Release.xcconfig` set `ADMOB_APP_ID`. Debug uses the Google sample id. Release uses this app’s id.
