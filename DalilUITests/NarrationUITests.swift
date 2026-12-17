//
//  NarrationUITests.swift
//  DalilUITests
//
//  Created by Muath Omarieh on 17/12/2026.
//

import XCTest

/// A place's **Listen** button plays its narration (the MP3 in `place-audio`). Needs the live backend
/// with a signed-in user, and the place id in `DALIL_NARRATION_PLACE` (pass
/// `TEST_RUNNER_DALIL_NARRATION_PLACE=<uuid>` and `TEST_RUNNER_DALIL_SHOTS_DIR=/path`); skipped otherwise.
final class NarrationUITests: XCTestCase {

  @MainActor
  func testListenPlaysTheNarration() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let placeId = environment["DALIL_NARRATION_PLACE"], let shots = environment["DALIL_SHOTS_DIR"] else {
      throw XCTSkip("Set TEST_RUNNER_DALIL_NARRATION_PLACE and TEST_RUNNER_DALIL_SHOTS_DIR.")
    }
    let app = XCUIApplication()
    app.launchArguments += ["-AppleLanguages", "(\(environment["DALIL_NARRATION_LANGUAGE"] ?? "en"))"]
    app.launchEnvironment["DALIL_DEMO_ROUTE"] = "detail:\(placeId)"
    app.launch()

    let listen = app.buttons.matching(NSPredicate(format: "label == 'Listen to the description' OR label == 'استمع إلى الوصف'")).firstMatch
    XCTAssertTrue(listen.waitForExistence(timeout: 15), "No Listen button: the place has no narration")
    listen.tap()
    let pause = app.buttons.matching(NSPredicate(format: "label == 'Pause narration' OR label == 'إيقاف السرد مؤقتًا'")).firstMatch
    XCTAssertTrue(pause.waitForExistence(timeout: 10), "Narration didn't start")
    sleep(4)
    let png = XCUIScreen.main.screenshot().pngRepresentation
    try? png.write(to: URL(fileURLWithPath: shots).appendingPathComponent("narration-\(environment["DALIL_NARRATION_LANGUAGE"] ?? "en").png"))
    pause.tap()
  }
}
