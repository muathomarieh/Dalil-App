//
//  CommentsUITests.swift
//  DalilUITests
//
//  Created by Muath Omarieh on 21/12/2026.
//

import XCTest

/// The launch splash, then a post's comment section: open it from the feed card, send a comment and
/// see the card's count follow. Needs in-memory data (the sample traveler is signed in and their
/// Treasury post has 2 comments): build with `SUPABASE_URL= SUPABASE_PUBLISHABLE_KEY=`. Saves a PNG
/// of each step; skipped unless the runner gets `DALIL_SHOTS_DIR` (pass `TEST_RUNNER_DALIL_SHOTS_DIR=/path`).
/// `DALIL_SHOTS_LANGUAGE` (`en` by default) sets the app language.
final class CommentsUITests: XCTestCase {

  @MainActor
  func testCommentSection() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let shots = environment["DALIL_SHOTS_DIR"], !shots.isEmpty else {
      throw XCTSkip("Set TEST_RUNNER_DALIL_SHOTS_DIR to take screenshots.")
    }
    let language = environment["DALIL_SHOTS_LANGUAGE"] ?? "en"
    let app = XCUIApplication()
    app.launchArguments += ["-AppleLanguages", "(\(language))"]
    // `DALIL_SHOTS_THEME=light` takes the screenshots in the light appearance.
    if let theme = environment["DALIL_SHOTS_THEME"] { app.launchEnvironment["DALIL_DEMO_THEME"] = theme }
    app.launch()

    func snap(_ name: String) {
      try? XCUIScreen.main.screenshot().pngRepresentation
        .write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name)-\(language).png"))
    }

    // The Welcome splash comes first, then the app on its own (no button to tap).
    snap("comments-01-splash")
    let tabBar = app.tabBars.firstMatch
    XCTAssertTrue(tabBar.waitForExistence(timeout: 10))
    XCTAssertFalse(tabBar.buttons["Store"].exists || tabBar.buttons["المتجر"].exists, "the Store tab is off")

    tabBar.buttons.matching(NSPredicate(format: "label == 'Community' OR label == 'المجتمع'")).firstMatch.tap()
    let commentsButton = app.buttons.matching(NSPredicate(format: "label == 'Comments' OR label == 'التعليقات'")).firstMatch
    XCTAssertTrue(commentsButton.waitForExistence(timeout: 10))
    snap("comments-02-feed")
    commentsButton.tap()

    let composer = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    sleep(1)
    snap("comments-03-sheet")

    composer.tap()
    composer.typeText(language == "ar" ? "منظر رائع!" : "Stunning view!")
    app.buttons.matching(NSPredicate(format: "label == 'Send comment' OR label == 'إرسال التعليق'")).firstMatch.tap()
    XCTAssertTrue(app.staticTexts[language == "ar" ? "منظر رائع!" : "Stunning view!"].waitForExistence(timeout: 5))
    sleep(1)
    snap("comments-04-sent")

    // Tapping a commenter's name closes the popup and opens their profile.
    app.buttons["Lina Haddad"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Joined' OR label BEGINSWITH 'انضم'")).firstMatch
      .waitForExistence(timeout: 5))
    sleep(1)
    snap("comments-05-profile")
  }
}
