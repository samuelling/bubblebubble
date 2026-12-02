# bubblebubble

Little pencil circles, each a different size, slowly spreading out from the corner
of a real surface: a wall, a table, a brown-paper-bag book cover.

An iPhone app (ARKit + SceneKit).

## How it goes

1. **Find a surface.** Point the phone at a wall, table, or book and move it slowly.
2. **Tap the corner.** The circles start there and spread toward the middle of your view.

While it draws:

- Twist with two fingers to line the corner up with a real edge.
- Pinch to make the circles bigger or smaller (they start life-size, 2 to 8.5 mm radius).
- Tortoise/hare slider sets the pencil's pace.
- Pencil darkens the surface like graphite; Chalk is for dark surfaces.
- Tap anywhere to hide or show the controls.

## Code map

- `CircleField.swift` decides where each circle goes and how the hand draws it.
- `Sheet.swift` turns strokes into thin ribbon meshes lying flat on the surface.
- `ARController.swift` runs ARKit: finds the surface, places the corner, handles gestures.
- `ContentView.swift`, `Studio.swift` are the SwiftUI steps and controls.

## Build

Open `bubblebubble.xcodeproj` in Xcode 16 or later, choose your iPhone, and press Run (iOS 17+).
The team is already set; bundle ID `com.samuelling.bubblebubble`.

## TestFlight

`.github/workflows/testflight.yml` archives the app and uploads it to App Store Connect. Run it from
Actions → TestFlight → Run workflow, or push a tag like `v1.0.1`. It needs three repository secrets:
`ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` (the text of an App Store Connect API key with the Admin role),
and an app record for `com.samuelling.bubblebubble` in App Store Connect.
