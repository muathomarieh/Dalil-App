//
//  ScreenshotTourUITests.swift
//  DalilUITests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import XCTest

/// Walks the main screens and saves a PNG of each, for design review.
/// Skipped unless the runner gets `DALIL_SHOTS_DIR` (pass `TEST_RUNNER_DALIL_SHOTS_DIR=/path` to xcodebuild).
/// Expects in-memory data (`API_BASE_URL =` in Secrets.xcconfig). `DALIL_SHOTS_PREFIX` names the run, e.g. "dark".
final class ScreenshotTourUITests: XCTestCase {

  private var directory: URL!
  private var prefix = ""
  private let app = XCUIApplication()

  override func setUpWithError() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let path = environment["DALIL_SHOTS_DIR"], !path.isEmpty else {
      throw XCTSkip("Set TEST_RUNNER_DALIL_SHOTS_DIR to take screenshots.")
    }
    directory = URL(fileURLWithPath: path)
    prefix = environment["DALIL_SHOTS_PREFIX"] ?? "shot"
    continueAfterFailure = true
  }

  @MainActor
  func testTour() throws {
    app.launch()

    // Home → Details
    XCTAssertTrue(app.tabBars.buttons["Explore"].waitForExistence(timeout: 10))
    snap("01-home")
    app.buttons["Petra, The Rose City"].firstMatch.tap()
    sleep(1)
    snap("02-details")
    app.navigationBars.buttons.firstMatch.tap()

    // Signed out
    app.tabBars.buttons["Profile"].tap()
    snap("03-profile-signed-out")
    app.buttons["Sign In"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Continue as Traveler"].waitForExistence(timeout: 5))
    snap("04-welcome")
    app.buttons["Continue as Traveler"].tap()
    sleep(1)
    // A vertical-axis TextField is exposed as a text view.
    let email = app.textViews["name@example.com"].exists ? app.textViews["name@example.com"] : app.textFields["name@example.com"]
    XCTAssertTrue(email.waitForExistence(timeout: 5))
    snap("05-auth")
    email.tap()
    email.typeText("traveler@dalil.dev")
    let password = app.secureTextFields["Password"]
    password.tap()
    password.typeText("DalilDemo123!")
    app.buttons["Sign In"].firstMatch.tap()

    // Signed in: the cover closes and Profile shows its edit button.
    if !app.buttons["Edit profile"].waitForExistence(timeout: 10) {
      snap("05b-auth-after-submit")
      XCTFail("Sign-in did not complete")
      return
    }
    dismissSavePasswordPrompt()
    app.buttons["Settings"].tap()
    let darkMode = app.switches.firstMatch
    XCTAssertTrue(darkMode.waitForExistence(timeout: 5))
    let wantsDark = prefix == "dark"
    if (darkMode.value as? String == "1") != wantsDark {
      darkMode.switches.firstMatch.tap()
    }
    sleep(1)
    snap("06-settings")
    app.navigationBars.buttons.firstMatch.tap()
    sleep(1)
    snap("07-profile")

    app.tabBars.buttons["Community"].tap()
    sleep(1)
    snap("08-community")
    app.buttons["New post"].tap()
    sleep(1)
    app.typeText("Sunrise over the Treasury #petra")
    snap("09-addpost")
  }

  // MARK: - Helpers

  /// AutoFill offers to save the password after sign-in; it covers the app.
  private func dismissSavePasswordPrompt() {
    let notNow = app.buttons["Not Now"]
    if notNow.waitForExistence(timeout: 4) {
      notNow.tap()
      sleep(1)
    }
  }

  private func snap(_ name: String) {
    let url = directory.appendingPathComponent("\(prefix)-\(name).png")
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
  }
}
