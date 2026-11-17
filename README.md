# Bough & Brook

A native iPhone puzzle about growing a small orchard. Place two-square plots, connect trees to water and sunlight, and harvest when you reach the goal. Undo, hints, retries and every campaign level work offline.

## Play

The campaign contains 24 authored gardens in four chapters. Reach the harvest goal to unlock the next garden; keep growing for silver and gold. Seeded gardens offer repeatable variations from a numeric seed.

The current game, best harvests and preferences stay in app-private local storage. Starting a different unfinished garden asks for confirmation. A failed new-garden save keeps the current garden and next seed unchanged. Persistent warnings explain saving failures; conflicts with a newer save require reopening the app.

Damaged originals are protected in up to eight distinct recovery copies before replacement. Repeated copies are deduplicated. If recovery storage is full or cannot be written, the original remains in place. The explicitly confirmed Reset all local progress action removes active progress and all recovery copies. Preference readback checks do not establish physical durability after power loss.

## Development

- SwiftUI app, iOS 17 and later, iPhone layouts.
- No account, backend, analytics, in-app purchase or live advertising SDK.
- Optional cosmetic preview exists only in Debug behind its explicit development launch flag.
- Existing bundle identifiers and save format are preserved.
- Original source assets and vector garden artwork are retained.

Run the core and actual application-model tests on a Mac:

```sh
swift test --jobs 2
```

The host model target exercises real persistence and transition logic. UIKit feedback and rendered iPhone screens require native validation. Open `PocketOrchard.xcodeproj` and use the `PocketOrchard` scheme for iPhone testing. Coordinate shared build and simulator resources before native work, use isolated outputs, and preserve other developers' installations.

This repository is a development candidate. Build success and host tests do not establish complete accessibility, physical-device performance, installation or store acceptance. Keep it private until the applicable release checks are complete.
