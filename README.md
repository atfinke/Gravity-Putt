# Gravity Putt

Mini golf in space!

Drag back anywhere and release to putt. The first shot teaches the curve of a planet's gravity. From hole three, tap or click the lower-left score to open Game Center. The two numbers show strokes on completed holes and strokes on the current hole. On Apple TV, use Play/Pause for Game Center.

Play the first 18 holes free on iOS and Mac. Then buy the original one-time unlock or choose **Play for It**. Ace hole 19 to play free through 36. The next chances are on 37, 55 and every 18 holes after that. Apple TV still has unrestricted play.

Preview the hole and go back as often as you like. Releasing a valid putt spends the attempt. If you miss, buying or restoring continues at stroke two from the saved lie. An out-of-bounds shot returns to the tee. Existing purchases and progress carry over.

### Saves and iCloud

Play saves locally and syncs when iCloud is available. Play for It previews without waiting for iCloud and saves the exact shot atomically on this device before launching the ball. If interrupted, the saved direction and power resume without spending another stroke. Disconnected devices can each attempt the same checkpoint before syncing; this is not a global single-shot guarantee. Same-account reconciliation keeps one whole course according to the existing progress ordering, with the highest earned limit (not added rewards); a settled shot wins over its in-flight snapshot and the server wins ties. Account-specific saves stay separate. An explicit policy for adopting an anonymous guest course into an existing account remains open.

The private CloudKit container is `iCloud.com.andrewfinke.space.golf`. Its `PuttCourse` record named `course` stores a complete course in `progress` (Bytes) or `archive` (Asset) for long games. StoreKit handles purchase ownership separately. Before release, verify both fields in Development, [deploy the schema to Production](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema), and verify the distribution profile supports the container.

### Local checks

Open `Gravity Putt/Gravity Putt.xcodeproj`. The `Gravity Putt Tests` scheme runs the shared tests on macOS. The `Gravity Putt iOS` scheme also runs purchase, restore and Ask to Buy tests on an iPhone simulator using the local `.storekit` file.

The Mac and Apple TV apps still target macOS 10.15 and tvOS 13.1. For local builds with Xcode 27.3, use `MACOSX_DEPLOYMENT_TARGET=12.0 ARCHS=x86_64` for Mac and `TVOS_DEPLOYMENT_TARGET=15.0` for Apple TV. The bundled Mac App Center framework is Intel-only.

### Graphics and performance

The game uses three repeating star layers, shared planet textures and a pool of up to 96 trail dots. On iOS the view requests the display's maximum frame rate when a drag starts. After the ball and camera settle, it drops to 30 Hz. Check frame pacing and thermal behavior on a physical device before making a frame-rate claim.

To compare renderer changes on the same Mac, run the following from the repo root in zsh. The tool uses the shared SpriteKit scene without opening a player save or starting Game Center or StoreKit.

```sh
mkdir -p build
xcrun swiftc -swift-version 5 -O -whole-module-optimization -parse-as-library \
  "Gravity Putt/Gravity Putt Shared"/{Common,Defines,GameScene,Nodes,Rendering,Utils}/*.swift \
  Tools/GraphicsCheck.swift -o build/graphics-check
build/graphics-check phone 60
build/graphics-check tablet 60
build/graphics-check phone 120
build/graphics-check phone 60 --stress
```

Each run replays two putts at a simulated 30, 60, 80, 90 or 120 Hz. Use the median of three fresh runs per setting. The tool measures CPU encoding, Metal execution and peak process memory over ten seconds after a one-second warm-up. It waits for each offscreen frame to finish. The stress option also advances through more than 100 generated holes and checks that scene and trail counts stay bounded.

### App Store artwork

Run `GravityPuttScreenshots-iOS` in a simulator for four landscape captures showing a putt in flight, aiming, playing from a planet and the first hole. The UI test attaches the images to the Xcode test result. Demo scenes run only in Debug on Simulator and never write to the player's save. English listing drafts live in `Gravity Putt/Fastlane/metadata/en-US`.

Fastlane Snapshot saves the unframed iPhone and iPad images in `Gravity Putt/Fastlane/captures/en-US`. From the repo root, generate three framed cards per device locally. The first-hole capture stays in the source folder for testing.

```sh
xcrun swift "Gravity Putt/Fastlane/StoreArtwork.swift" \
  "Gravity Putt/Fastlane/captures/en-US" "Gravity Putt/Fastlane/screenshots/en-US"
```

### Checking the update

On a physical iPhone, check Game Center sign-in and leaderboard reporting, then finish hole 18 and relaunch. Confirm the saved score on hole 19.

- Preview Play for It and go back. A tap or cancelled drag should leave the shot available.
- Release a shot and relaunch in flight. Confirm the same shot plays once. After an ace, check access through 36 and the next offer on 37.
- Miss, relaunch and verify that buying in the Apple sandbox preserves the landing and one stroke. Check restore on a fresh installation and upgrade an existing owner separately.
- With a development iCloud account, verify that a fresh install restores the same progress. With iCloud signed out, confirm ordinary play, Play for It and restore still work. Check that a failed local write keeps the shot unspent and that relaunch resumes the exact committed shot.

Compare distinct players who putt (`stroke`), finish the free course (`completed18`), see a price (`unlimitedOfferShown`), attempt a purchase (`purchaseAttempt`) and complete one (`purchaseCompleted`). Track `playForItShot`, `playForItWon` and `playForItMissed` by hole. Finishing 19 records `completed19` on either path. Only a paid first stroke on 19 records `unlimitedPlayed`, so a purchase after a miss is counted separately. Keep cancellations, pending approvals, failures and restores separate. Verify paid units and proceeds in App Store Connect.

### Potential Future Improvements

-   Game Controllers
-   Toggle Haptics
-   Audio
-   Obstacles
