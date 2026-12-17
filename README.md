# RAAHA – SwiftUI prototype (frontend only)

Open `Raaha.xcodeproj` in **Xcode 16 or later** (Xcode 26 recommended for Liquid Glass), pick an iPhone simulator, press Run.

* iOS 17+ · SwiftUI · no backend, no network · all content is in `Raaha/Models/MockData.swift`
* Font: system font (SF Pro) via Dynamic Type text styles. Palette: `Raaha/Theme/Theme.swift`
* The project uses a synchronized folder, so new files you add under `Raaha/` are picked up automatically.

## Flow
Home → Plan Journey → Route Options → (Fastest / Cheapest / Most Comfortable) → Start Journey →
live legs (tap the "Next Transfer" card to advance; "Missed my train!" on the Train leg) → Destination Reached.
Explore → Plan Ahead → Check → Trip Preview → Save Trip → Trip Saved.

## Placeholders to replace with your Figma originals
Photos and the Home illustration were cropped from your PNG exports (low resolution). Drop the original
files into `Raaha/Assets.xcassets` using the same image-set names. The auto-rickshaw glyph (`icon_auto`) is
a simple vector placeholder.

## Dynamic Island (Live Activity)
Shown only during a live journey: it starts on **Start Journey**, follows every leg, and ends at **Destination Reached** (or when you leave the journey).

* `Shared/RaahaJourneyAttributes.swift` – the data the island shows (compiled into the app *and* the extension)
* `RaahaLiveActivity/` – widget extension that draws the compact, minimal and expanded island and the Lock Screen card
* `Raaha/Features/Journey/LiveActivity/JourneyLiveActivityController.swift` – starts / updates / ends it from the journey sheet
* Alerts pop the island open only for: get off at next stop, change to the next vehicle, missed train, arrived.
* To preview every state without running the app: open `RaahaJourneyLiveActivity.swift` and use the Xcode canvas.
* To see it live: run on an iPhone 14 Pro or newer simulator, start a journey, then press ⇧⌘H to go to the Home Screen.
