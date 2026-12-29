//
//  GravityPuttScreenshots_iOS.swift
//  GravityPuttScreenshots-iOS
//

import XCTest

final class GravityPuttScreenshots_iOS: XCTestCase {
    func testScreenshots() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        for (index, shot) in ["curve", "aim", "landing", "first"].enumerated() {
            let app = XCUIApplication()
            let directory = try? Snapshot.pathPrefix()?.appendingPathComponent("screenshots")
            let fastlane = directory.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            if fastlane { setupSnapshot(app, waitForAnimations: false) }
            app.launchArguments += ["-FASTLANE_SNAPSHOT", "YES", "-PUTT_SCREENSHOT", shot]
            app.launch()
            let ready = app.descendants(matching: .any)["ready-\(shot)"]
            XCTAssertTrue(ready.waitForExistence(timeout: 15), "Missing \(shot) scene")
            let name = "0\(index + 1)-\(shot)"
            XCTAssertFalse(app.alerts.firstMatch.exists)
            XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists)
            let screen = XCUIScreen.main.screenshot()
            XCTAssertGreaterThan(screen.image.size.width, screen.image.size.height)
            let png = try screen.galleryPNG()
            let image = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
            image.name = name
            image.lifetime = .keepAlways
            add(image)
            if fastlane { snapshot(name, timeWaitingForIdle: 0) }
            app.terminate()
        }
    }
}

// Render an opaque, standard-range PNG in landscape, independent of EXIF orientation.
extension XCUIScreenshot {
    func galleryPNG() throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        let rendered = renderer.image { _ in image.draw(at: .zero) }
        return try XCTUnwrap(rendered.pngData())
    }
}
