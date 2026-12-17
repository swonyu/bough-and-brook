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

Run `swift test` on a Mac for the rules and application model, including save recovery and navigation after a failed write. Open [PocketOrchard.xcodeproj](PocketOrchard.xcodeproj) and choose the **PocketOrchard** scheme to play on an iPhone simulator.

This is development source. Haptics, accessibility and performance on physical iPhones still need separate checks.
