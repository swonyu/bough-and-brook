# Bough & Brook

Grow an orchard on iPhone. Place two-square plots to connect trees to water and sunlight. Play 24 gardens across four chapters or enter a seed to repeat a layout.

<p align="center">
  <a href="docs/play.jpg"><img src="docs/play.jpg" width="280" alt="A dashed outline marks a sun and a tree beside three fruit trees. Rotate and Plant sit below the grid."></a><br>
  <em>Garden 19 on the iPhone simulator. A hint shows where the next plot fits.</em>
</p>

## Play

Open [PocketOrchard.xcodeproj](PocketOrchard.xcodeproj) in Xcode. Run **PocketOrchard** on an iPhone simulator with iOS 17 or later.

Choose **Plant my first orchard**. Tap **Hint** and then **Plant**. The tree goes just right of the pond with the sun above it. Tap **Harvest 2 fruit** to unlock the next garden or **Undo** to take the plot back.

If your placements differ from the [suggested route](PocketOrchard/Core/LevelCatalog.swift), **Hint** offers a restart. Choose **Keep my path** to continue with your own layout.

## Development

### Why a watered tree can score zero

Water travels through connected trees, even ones in shade. Sunlight only reaches trees that share an edge with a sun. Diagonals count for neither.

Pause in [OrchardEngine.swift](PocketOrchard/Core/OrchardEngine.swift) after `harvest` builds `statuses`. A tree only scores when both `watered` and `sunlit` are true.

Run `swift test --jobs 2` from the repository root with Swift 6 on macOS 13 or later. The [rules tests](Tests/PocketOrchardCoreTests/OrchardEngineTests.swift) include a shaded tree that carries water to a sunny one.

## Local saves

[OrchardStore](PocketOrchard/App/OrchardStore.swift) saves a new garden before switching boards. A failed write leaves the current garden and next seed unchanged. If another session changed the save, reopen the app.

[GardenPersistence](PocketOrchard/Core/GardenPersistence.swift) keeps up to eight distinct damaged saves. If it can’t keep another copy, the original stays in place. Confirming **Reset all local progress** erases progress and recovery copies.

The game uses original vector artwork and works offline without accounts, analytics, purchases or ads. The cosmetic preview requires a Debug launch flag. Haptics, accessibility and performance still need physical iPhone checks.
