# Individual Contributions

Name: Bryce Leidgertwood
Course: CSC 4360 - Mobile App Development
Project: PropertyPulse

## Development Contributions

- Configured and tested the Android development environment.
- Fixed the Firebase emulator API key issue affecting callable functions.
- Improved Git ignore configuration to exclude generated files and local configuration.
- Added request data validation across seven Firebase callable functions.
- Improved Firebase Storage security by validating photo path ownership.
- Improved Firestore security by rejecting empty notification tokens.
- Added automated regression tests for malformed Cloud Function requests.
- Expanded integration tests for notification token validation and published photo access.

## Testing and Verification

- Verified buyer and seller authentication.
- Tested property browsing, searching, filtering, and comparisons.
- Verified viewing requests, seller confirmation, and notifications.
- Ran automated backend tests: 6 passed, 0 failed.
- Ran Firebase emulator integration tests: 5 test groups passed.

## Limitations

Testing was performed using local Firebase emulators.
Production Firebase services and push notification delivery were not verified.
Mismatched photo ownership rejection was not directly tested.

## Tools Used

- Flutter and Dart
- Firebase Authentication
- Cloud Firestore
- Firebase Cloud Functions
- Firebase Storage
- Node.js
- Android Studio
- Visual Studio Code
- Git and GitHub
- ChatGPT for development assistance and debugging
