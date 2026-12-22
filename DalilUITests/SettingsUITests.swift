//
//  SettingsUITests.swift
//  DalilUITests
//
//  Created by Muath Omarieh on 18/12/2026.
//

import XCTest

/// Settings' red Emergency button opens the Emergency screen. Saves a PNG of each step. Skipped
/// unless the runner gets `DALIL_SHOTS_DIR` (pass `TEST_RUNNER_DALIL_SHOTS_DIR=/path` to xcodebuild).
/// `DALIL_SHOTS_LANGUAGE` (`en` by default) sets the app language.
final class SettingsUITests: XCTestCase {

  @MainActor
  func testEmergencyButtonOpensEmergency() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let shots = environment["DALIL_SHOTS_DIR"], !shots.isEmpty else {
      throw XCTSkip("Set TEST_RUNNER_DALIL_SHOTS_DIR to take screenshots.")
    }
    let language = environment["DALIL_SHOTS_LANGUAGE"] ?? "en"
    let app = XCUIApplication()
    app.launchArguments += ["-AppleLanguages", "(\(language))"]
    app.launchEnvironment["DALIL_DEMO_ROUTE"] = "settings"
    app.launch()

    let sos = app.buttons.matching(NSPredicate(format: "label == 'Emergency' OR label == 'الطوارئ'")).firstMatch
    XCTAssertTrue(sos.waitForExistence(timeout: 10))
    app.swipeUp()
    sleep(1)
    try? XCUIScreen.main.screenshot().pngRepresentation
      .write(to: URL(fileURLWithPath: shots).appendingPathComponent("settings-sos-\(language).png"))
    sos.tap()
    XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS '911'")).firstMatch.waitForExistence(timeout: 5))
  }

  /// The Language row offers English and Arabic inside the app instead of leaving for iOS Settings.
  @MainActor
  func testLanguageChoiceStaysInTheApp() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let shots = environment["DALIL_SHOTS_DIR"], !shots.isEmpty else {
      throw XCTSkip("Set TEST_RUNNER_DALIL_SHOTS_DIR to take screenshots.")
    }
    let app = XCUIApplication()
    app.launchArguments += ["-AppleLanguages", "(en)"]
    app.launchEnvironment["DALIL_DEMO_ROUTE"] = "settings"
    app.launch()

    let language = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Language'")).firstMatch
    XCTAssertTrue(language.waitForExistence(timeout: 10))
    language.tap()
    XCTAssertTrue(app.buttons["العربية"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["English"].exists)
    sleep(1)
    try? XCUIScreen.main.screenshot().pngRepresentation
      .write(to: URL(fileURLWithPath: shots).appendingPathComponent("settings-language-en.png"))
    XCTAssertEqual(app.state, .runningForeground, "the app stays open")
  }
}
