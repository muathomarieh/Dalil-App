//
//  WidgetUITests.swift
//  DalilUITests
//
//  Created by Muath Omarieh on 17/12/2026.
//

import XCTest

/// The widgets' side of the app: `dalil://` links open the right screen, and the widgets can be added
/// from the Home Screen gallery. Saves a PNG of each step. Skipped unless the runner gets
/// `DALIL_SHOTS_DIR` (pass `TEST_RUNNER_DALIL_SHOTS_DIR=/path` to xcodebuild). Expects in-memory data
/// and an English simulator (the Home Screen's buttons are found by their English names).
final class WidgetUITests: XCTestCase {

  private var directory: URL!
  private let app = XCUIApplication()
  private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  override func setUpWithError() throws {
    guard let path = ProcessInfo.processInfo.environment["DALIL_SHOTS_DIR"], !path.isEmpty else {
      throw XCTSkip("Set TEST_RUNNER_DALIL_SHOTS_DIR to take screenshots.")
    }
    directory = URL(fileURLWithPath: path)
    continueAfterFailure = true
  }

  @MainActor
  func testLinksOpenTheirScreens() throws {
    app.launch()
    XCTAssertTrue(app.tabBars.buttons["Explore"].waitForExistence(timeout: 10))

    open("dalil://emergency")
    XCTAssertTrue(app.navigationBars["Emergency"].waitForExistence(timeout: 5))
    snap("link-emergency")

    open("dalil://place/qasr-kharana")
    XCTAssertTrue(app.staticTexts["Qasr Kharana - The Desert Fortress"].waitForExistence(timeout: 5))
    snap("link-place")

    open("dalil://ask")
    sleep(2)
    snap("link-ask")
  }

  @MainActor
  func testWidgetGallery() throws {
    // Opening the app saves the places the widgets show.
    app.launch()
    XCTAssertTrue(app.tabBars.buttons["Explore"].waitForExistence(timeout: 10))
    sleep(3)

    springboard.activate()
    sleep(2)
    // The gallery's pages: Place of the Day small, medium, large; Ask Dalil; Emergency.
    addWidget(page: 3)
    addWidget(page: 4)
    addWidget(page: 1)
    addWidget(page: 0)
    if springboard.buttons["Done"].waitForExistence(timeout: 3) { springboard.buttons["Done"].tap() }
    sleep(3)
    snap("home-widgets")
  }

  /// Adds the Dalil widget on gallery `page` to the Home Screen.
  private func addWidget(page: Int) {
    if !springboard.buttons["Done"].exists {
      springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).press(forDuration: 1.5)
      sleep(1)
    }
    if springboard.buttons["Edit"].waitForExistence(timeout: 3) { springboard.buttons["Edit"].tap() }
    let addWidget = springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add Widget'")).firstMatch
    if addWidget.waitForExistence(timeout: 3) { addWidget.tap() }
    sleep(1)
    let search = springboard.searchFields.firstMatch
    if search.waitForExistence(timeout: 3) {
      search.tap()
      search.typeText("Dalil")
      sleep(1)
    }
    springboard.cells.containing(.staticText, identifier: "Dalil").firstMatch.tap()
    sleep(2)
    for _ in 0..<page {
      springboard.swipeLeft()
      sleep(1)
    }
    sleep(2)
    snap("gallery-page-\(page)")
    springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add Widget'")).firstMatch.tap()
    sleep(2)
  }

  // MARK: - Helpers
  /// Opens `link` as a widget tap would, accepting the "Open in Dalil?" prompt the simulator adds.
  private func open(_ link: String) {
    XCUIDevice.shared.system.open(URL(string: link)!)
    let button = springboard.buttons["Open"]
    if button.waitForExistence(timeout: 3) { button.tap() }
    sleep(2)
  }

  private func snap(_ name: String) {
    let png = XCUIScreen.main.screenshot().pngRepresentation
    try? png.write(to: directory.appendingPathComponent("\(name).png"))
  }
}
