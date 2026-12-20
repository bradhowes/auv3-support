
import Foundation
import SnapshotTesting
import SwiftUI
import XCTest

#if os(iOS)

extension XCTestCase {
  var waitforExistenceTimeout: Double { 10.0 }
  var imagePrecision: Float { 1.0 }
  var perceptualPrecision: Float { 1.0 }

  @MainActor
  func launchedApp(_ launchArguments: [String] = ["UITEST", "NO_SCROLLTO"], dismissNotice: Bool = true) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = launchArguments
    app.launch()
    app.activate()

    let ok = app.buttons["OK"].firstMatch
    XCTAssertTrue(ok.waitForExistence(timeout: waitforExistenceTimeout))

    if dismissNotice {
      ok.tap()
      XCTAssertTrue(ok.waitForNonExistence(timeout: waitforExistenceTimeout))
    }

    return app
  }

  func delay(for timeInterval: TimeInterval) {
    let delayExpectation = XCTestExpectation()
    delayExpectation.isInverted = true
    wait(for: [delayExpectation], timeout: timeInterval)
  }

  var snapshot: Snapshotting<UIImage, UIImage> { .image(precision: imagePrecision, perceptualPrecision: perceptualPrecision) }
  var isOnGithub: Bool { !(ProcessInfo.processInfo.environment["SNAPSHOT_ARTIFACTS"]?.isEmpty ?? true) }
}

extension TimeInterval {
  static var animation: Self { 1.0 }
}

final class AUv3DemoUITests: XCTestCase {

  override func setUp() async throws {
    try await super.setUp()
    continueAfterFailure = false
    await MainActor.run {
      XCUIDevice.shared.appearance = .dark
#if os(iOS)
      XCUIDevice.shared.orientation = .portrait
#endif
    }
  }

  @MainActor
  func disabled_testFirstTime_macOS() throws {
    let app = XCUIApplication()
    app.launch()
    app.activate()
    app.windows["AUv3Demo"].firstMatch.click()

    let msg = app.staticTexts.element(boundBy: app.staticTexts.count - 1).value as! String
    XCTAssertTrue(msg.contains("'B-Ray: AUv3DemoExtension' (v1.2.3)"))

    // Host is disabled while the message is up.
    XCTAssertTrue(app.buttons["Play"].firstMatch.isEnabled == false)
    XCTAssertTrue(app.buttons["Bypass"].firstMatch.isEnabled == false)
    // Preset labels in the segmented bar.
    XCTAssertTrue(app.staticTexts["1"].firstMatch.isEnabled == false)
    XCTAssertTrue(app.staticTexts["2"].firstMatch.isEnabled == false)
    XCTAssertTrue(app.staticTexts["3"].firstMatch.isEnabled == false)
    XCTAssertTrue(app.staticTexts["4"].firstMatch.isEnabled == false)

    XCTAssertTrue(app.menuBarItems["Actions"].menuItems["Play"].isEnabled == false)
    XCTAssertTrue(app.menuBarItems["Actions"].menuItems["Bypass"].isEnabled == false)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["New Preset"].isEnabled == false)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Rename"].isEnabled == false)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Update"].isEnabled == false)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Delete"].isEnabled == false)

    // The prompt could be animating into view even while the OK button is available. Take a picture when it should be done.
    delay(for: .animation)
    let image1 = app.windows.firstMatch.screenshot().image
    withSnapshotTesting(record: .failed) {
      if !isOnGithub {
        assertSnapshot(of: image1.sansStatusBar, as: snapshot)
      }
    }

    // Dismiss the notice.
    app.buttons["OK"].firstMatch.tap()
    XCTAssertTrue(app.buttons["OK"].firstMatch.waitForNonExistence(timeout: waitforExistenceTimeout))

    // print(app.debugDescription)

    // Host controls are now enabled
    XCTAssertTrue(app.buttons["Play"].firstMatch.isEnabled)
    XCTAssertTrue(app.buttons["Bypass"].firstMatch.isEnabled)
    XCTAssertTrue(app.staticTexts["1"].firstMatch.isEnabled)
    XCTAssertTrue(app.staticTexts["2"].firstMatch.isEnabled)
    XCTAssertTrue(app.staticTexts["3"].firstMatch.isEnabled)
    XCTAssertTrue(app.staticTexts["4"].firstMatch.isEnabled)
    XCTAssertTrue(app.buttons["Default"].firstMatch.isEnabled)

    XCTAssertTrue(app.menuBarItems["Actions"].menuItems["Play"].isEnabled)
    XCTAssertTrue(app.menuBarItems["Actions"].menuItems["Bypass"].isEnabled == false)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["New Preset"].isEnabled)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Rename"].isEnabled == false)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Update"].isEnabled == false)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Delete"].isEnabled == false)

    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Default"].isEnabled) // current
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Full"].isEnabled)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["Half"].isEnabled)
    XCTAssertTrue(app.menuBarItems["Presets"].menuItems["None"].isEnabled)
  }

  @MainActor
  func testFirstTime() throws {
    let app = XCUIApplication()
    app.launch()
    app.activate()

    print(app.debugDescription)

    // Wait for the initial message shown the first time the app is launched on a new device.
    XCTAssertTrue(app.buttons["OK"].firstMatch.waitForExistence(timeout: waitforExistenceTimeout))

    let msg = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "The AUv3 component")).firstMatch.label
    XCTAssertTrue(msg.contains("'B-Ray: AUv3DemoExtension' (v1.2.3)"))

    // Host is disabled while the message is up.
    XCTAssertTrue(app.buttons["Play"].firstMatch.isEnabled == false)
    XCTAssertTrue(app.buttons["Bypass"].firstMatch.isEnabled == false)
    // Preset labels in the segmented bar.
    XCTAssertTrue(app.staticTexts["1"].firstMatch.isEnabled == false)
    XCTAssertTrue(app.staticTexts["2"].firstMatch.isEnabled == false)
    XCTAssertTrue(app.staticTexts["3"].firstMatch.isEnabled == false)
    XCTAssertTrue(app.staticTexts["4"].firstMatch.isEnabled == false)
    // The current preset and pop-up menu
    XCTAssertTrue(app.buttons["Default"].firstMatch.isEnabled == false)

    // The prompt could be animating into view even while the OK button is available. Take a picture when it should be done.
    delay(for: .animation)
    let image1 = app.windows.firstMatch.screenshot().image
    withSnapshotTesting(record: .failed) {
      if !isOnGithub {
        assertSnapshot(of: image1.sansStatusBar, as: snapshot)
      }
    }

    // Dismiss the notice.
    app.buttons["OK"].firstMatch.tap()
    XCTAssertTrue(app.buttons["OK"].firstMatch.waitForNonExistence(timeout: waitforExistenceTimeout))

    // print(app.debugDescription)

    // Host controls are now enabled
    XCTAssertTrue(app.buttons["Play"].firstMatch.isEnabled)
    XCTAssertTrue(app.buttons["Bypass"].firstMatch.isEnabled)
    XCTAssertTrue(app.staticTexts["1"].firstMatch.isEnabled)
    XCTAssertTrue(app.staticTexts["2"].firstMatch.isEnabled)
    XCTAssertTrue(app.staticTexts["3"].firstMatch.isEnabled)
    XCTAssertTrue(app.staticTexts["4"].firstMatch.isEnabled)
    XCTAssertTrue(app.buttons["Default"].firstMatch.isEnabled)

    //      XCUIDevice.shared.press(.home)
  }

  @MainActor
  func testSwitchingPresets() {
    let app = launchedApp()

    // At start the "Default" preset is active ("1" button) with a value of 0.34
    XCTAssertTrue(app.buttons["Default"].firstMatch.exists)
    XCTAssertEqual("0.34", app.otherElements["Gain"].value as! String)

    app.staticTexts["2"].firstMatch.tap()

    // Now the "2" preset is active, which is "None" at a value of 0.0
    XCTAssertTrue(app.buttons["Default"].firstMatch.exists == false)
    XCTAssertTrue(app.buttons["None"].firstMatch.exists)
    XCTAssertEqual("0", app.otherElements["Gain"].value as! String)

    // Tapping again should keep everything the same.
    app.staticTexts["2"].firstMatch.tap()

    XCTAssertTrue(app.buttons["Default"].firstMatch.exists == false)
    XCTAssertTrue(app.buttons["None"].firstMatch.exists)
    XCTAssertEqual("0", app.otherElements["Gain"].value as! String)
  }
}

// Source - https://stackoverflow.com/a/48110726
// Posted by Mark Leonard, modified by community. See post 'Timeline' for change history
// Retrieved 2026-06-02, License - CC BY-SA 4.0

public extension UIImage {
  func croppedImage(inRect rect: CGRect) -> UIImage {
    let rad: (Double) -> CGFloat = { deg in
      return CGFloat(deg / 180.0 * .pi)
    }
    var rectTransform: CGAffineTransform
    switch imageOrientation {
    case .left:
      let rotation = CGAffineTransform(rotationAngle: rad(90))
      rectTransform = rotation.translatedBy(x: 0, y: -size.height)
    case .right:
      let rotation = CGAffineTransform(rotationAngle: rad(-90))
      rectTransform = rotation.translatedBy(x: -size.width, y: 0)
    case .down:
      let rotation = CGAffineTransform(rotationAngle: rad(-180))
      rectTransform = rotation.translatedBy(x: -size.width, y: -size.height)
    default:
      rectTransform = .identity
    }
    rectTransform = rectTransform.scaledBy(x: scale, y: scale)
    let transformedRect = rect.applying(rectTransform)
    let imageRef = cgImage!.cropping(to: transformedRect)!
    let result = UIImage(cgImage: imageRef, scale: scale, orientation: imageOrientation)
    return result
  }

  var sansStatusBar: UIImage {
    let height: CGFloat = 32.0
    return croppedImage(inRect: .init(x: 0, y: height, width: self.size.width, height: self.size.height - height))
  }
}

#endif // os(iOS)
