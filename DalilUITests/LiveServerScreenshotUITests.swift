//
//  LiveServerScreenshotUITests.swift
//  DalilUITests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import XCTest

/// Signs in to the real local server with the seeded demo traveler and screenshots Home, Community,
/// Store, a product, and the bag — proof that server data (incl. asset-name images) renders.
/// Skipped unless `TEST_RUNNER_DALIL_LIVE_SHOTS_DIR=/path`; needs a Debug build pointed at
/// `http://localhost:8080` and `swift run App serve` running with the dev seed.
final class LiveServerScreenshotUITests: XCTestCase {

  private var directory: URL!
  private let app = XCUIApplication()
  /// "Nabataean Sun Pendant" — physical, seller business@dalil.dev (server `StoreSeed`).
  private let productId = "7260a1fe-2e7c-4546-8285-e6d75dbafe87"

  override func setUpWithError() throws {
    guard let path = ProcessInfo.processInfo.environment["DALIL_LIVE_SHOTS_DIR"], !path.isEmpty else {
      throw XCTSkip("Set TEST_RUNNER_DALIL_LIVE_SHOTS_DIR to take live-server screenshots.")
    }
    directory = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    continueAfterFailure = true
  }

  @MainActor
  func testLiveTour() throws {
    app.launch()
    XCTAssertTrue(app.tabBars.buttons["Explore"].waitForExistence(timeout: 15))
    signInIfNeeded()

    // The first tap after sign-in can land while the cover is still dismissing; retry until Home shows.
    let petra = app.buttons["Petra, The Rose City"].firstMatch
    for _ in 0..<3 where !petra.exists {
      app.tabBars.buttons["Explore"].tap()
      _ = petra.waitForExistence(timeout: 5)
    }
    XCTAssertTrue(petra.exists, "server places loaded")
    sleep(2)
    snap("01-home")

    app.tabBars.buttons["Community"].tap()
    sleep(3)
    snap("02-community")

    app.tabBars.buttons["Store"].tap()
    sleep(3)
    snap("03-store")

    // Relaunch straight into the product (tokens survive in the Keychain).
    app.terminate()
    app.launchEnvironment["DALIL_DEMO_ROUTE"] = "product:\(productId)"
    app.launch()
    let add = app.buttons["Add to cart"].firstMatch
    XCTAssertTrue(add.waitForExistence(timeout: 15), "product detail loaded")
    sleep(2)
    snap("04-product")
    add.tap()
    sleep(2)

    app.terminate()
    app.launchEnvironment["DALIL_DEMO_ROUTE"] = "cart"
    app.launch()
    sleep(5)
    snap("05-cart")
  }

  // MARK: - Helpers

  @MainActor
  private func signInIfNeeded() {
    app.tabBars.buttons["Profile"].tap()
    let signIn = app.buttons["Sign In"].firstMatch
    guard signIn.waitForExistence(timeout: 5) else { return }
    signIn.tap()
    let traveler = app.buttons["Continue as Traveler"]
    XCTAssertTrue(traveler.waitForExistence(timeout: 5))
    traveler.tap()
    sleep(1)
    let email = app.textViews["name@example.com"].exists ? app.textViews["name@example.com"] : app.textFields["name@example.com"]
    XCTAssertTrue(email.waitForExistence(timeout: 5))
    email.tap()
    email.typeText("traveler@dalil.dev")
    let password = app.secureTextFields["Password"]
    password.tap()
    password.typeText("DalilDemo123!")
    snap("00-auth")
    app.buttons["Sign In"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Edit profile"].waitForExistence(timeout: 15), "signed in against the server")
    let notNow = app.buttons["Not Now"]
    if notNow.waitForExistence(timeout: 4) { notNow.tap() }
  }

  private func snap(_ name: String) {
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
  }
}
