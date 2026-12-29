# Gravity Putt

Mini golf in space!

Drag back and release to putt around planets. From hole three, tap the score (or Play/Pause on Apple TV) to open Game Center.

## Play

- The first 18 holes are free on iOS and Mac; Apple TV has unrestricted play.
- Unlock unlimited play once, or **Play for It**: ace hole 19 to unlock through 36, then earn another 18 holes at each checkpoint.
- Preview freely. Releasing a valid shot spends the attempt. After a miss, buying or restoring continues from the saved lie at stroke two.

Progress saves locally and syncs with iCloud when available. Play for It commits the exact shot before launch and resumes it after interruption. Old saves and purchases carry over. Same-account sync keeps one complete course and the highest earned limit; disconnected devices can independently attempt the same checkpoint. Account saves stay separate.

## Development

Open `Gravity Putt/Gravity Putt.xcodeproj`. Use **Gravity Putt Tests** for shared macOS tests or **Gravity Putt iOS** for native and local StoreKit tests. Mac builds target Apple silicon (macOS 12+); Apple TV targets tvOS 15+. All three apps use the existing bundle-matched Firebase configuration for analytics and crashes; platform event delivery and symbol upload still need release verification.

The game uses the active display refresh rate while playing and drops to 30 Hz after 0.8 seconds at rest to save power. Measure frame pacing on hardware. To replay two putts and inspect renderer performance without accessing player data:

```sh
mkdir -p build
xcrun swiftc -swift-version 5 -O -whole-module-optimization -parse-as-library \
  "Gravity Putt/Gravity Putt Shared"/{Common,Defines,GameScene,Nodes,Rendering,Utils}/*.swift \
  Tools/GraphicsCheck.swift -o build/graphics-check
build/graphics-check phone 60
build/graphics-check phone 120 --stress
```

## Release checks

- Verify Game Center, existing owner upgrades, sandbox purchase/restore, and both Play for It outcomes after relaunch. Check offline recovery and two-device reconciliation; guest adoption into an existing account remains an open decision.
- The private CloudKit container `iCloud.com.andrewfinke.space.golf` stores complete progress in the `PuttCourse` record (`progress` Bytes or `archive` Asset). Verify Development, [deploy the schema to Production](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema), and check distribution signing.
- Verify gameplay, paywall, purchase and Play for It analytics on a physical device, then compare paid units and proceeds in App Store Connect.
- Use `GravityPuttScreenshots-iOS` for isolated Debug simulator captures and `Gravity Putt/Fastlane/StoreArtwork.swift` for framed store artwork. Listing drafts live in `Gravity Putt/Fastlane/metadata/en-US`.
