//
//  AgentActionUITests.swift
//  DalilUITests
//
//  Created by Muath Omarieh on 23/12/2026.
//

import XCTest

/// The AI guide does what it's asked: a question typed in the chat or asked of the floating oryx opens
/// a place, a screen or the post editor with a draft. Nothing is posted. Needs the live backend and an
/// account (`TEST_RUNNER_DALIL_TEST_EMAIL`, `TEST_RUNNER_DALIL_TEST_PASSWORD`), and saves a PNG of each
/// step in `TEST_RUNNER_DALIL_SHOTS_DIR`; skipped otherwise. Each test asks OpenAI real questions.
final class AgentActionUITests: XCTestCase {

  private let app = XCUIApplication()
  private var shots = ""

  override func setUpWithError() throws {
    guard let path = ProcessInfo.processInfo.environment["DALIL_SHOTS_DIR"], !path.isEmpty,
          ProcessInfo.processInfo.environment["DALIL_TEST_PASSWORD"] != nil else {
      throw XCTSkip("Set TEST_RUNNER_DALIL_SHOTS_DIR, _TEST_EMAIL and _TEST_PASSWORD.")
    }
    shots = path
    continueAfterFailure = true
  }

  @MainActor
  func testChatOpensAPlace() {
    launch(["DALIL_DEMO_ROUTE": "chat", "DALIL_DEMO_CHAT": "Open Qasr Kharana"])
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Qasr Kharana'")).firstMatch.waitForExistence(timeout: 30))
    snapSeries("chat-place")
  }

  @MainActor
  func testChatDraftsAPost() {
    launch(["DALIL_DEMO_ROUTE": "chat", "DALIL_DEMO_CHAT": "Write a post about my sunrise walk through the Siq in Petra"])
    snapSeries("chat-draft")
    XCTAssertTrue(app.buttons["Remove location"].waitForExistence(timeout: 20), "the draft carries its place")
    snap("chat-draft-final")
  }

  @MainActor
  func testArabicChatDraftsAPost() {
    launch(["DALIL_DEMO_ROUTE": "chat", "DALIL_DEMO_CHAT": "اكتب منشور عن زيارتي لقصر خرانة"], language: "ar")
    snapSeries("chat-draft-ar")
    XCTAssertTrue(app.buttons["إزالة الموقع"].waitForExistence(timeout: 20), "the draft carries its place")
  }

  @MainActor
  func testVoiceOpensSettings() {
    launch(["DALIL_DEMO_VOICE": "Open settings"])
    snapSeries("voice-settings")
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15) || app.staticTexts["Settings"].exists)
  }

  @MainActor
  func testVoiceDraftsAPost() {
    launch(["DALIL_DEMO_VOICE": "Write a post about Petra at night"])
    snapSeries("voice-draft")
    XCTAssertTrue(app.buttons["Remove location"].waitForExistence(timeout: 20), "the draft carries its place")
  }

  @MainActor
  func testGreeting() {
    launch(["DALIL_DEMO_ROUTE": "chat"])
    sleep(4)
    snap("greeting")
  }

  /// The text field sits right above the keyboard and the header stays on screen.
  @MainActor
  func testKeyboardKeepsTheTextFieldVisible() {
    for language in ["en", "ar"] {
      launch(["DALIL_DEMO_ROUTE": "chat:petra"], language: language)
      checkKeyboard("keyboard-\(language)", language: language)
    }
  }

  /// Same with messages on screen. Needs a build on in-memory data (`SUPABASE_URL=""`), so no real question is spent.
  @MainActor
  func testKeyboardInAConversation() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] == "1", "in-memory build only")
    for language in ["en", "ar"] {
      launch(["DALIL_DEMO_ROUTE": "chat", "DALIL_DEMO_CHAT": "How old is Petra?"], language: language)
      sleep(8)
      checkKeyboard("keyboard-messages-\(language)", language: language)
    }
  }

  // MARK: - Helpers

  /// Launches with the demo hooks, signing in first when the app is signed out.
  private func launch(_ hooks: [String: String], language: String = "en") {
    app.launchArguments = ["-AppleLanguages", "(en)"]
    app.launch()
    let email = app.textFields.firstMatch
    if app.secureTextFields.firstMatch.waitForExistence(timeout: 8) {
      let environment = ProcessInfo.processInfo.environment
      email.tap()
      email.typeText(environment["DALIL_TEST_EMAIL"] ?? "")
      app.secureTextFields.firstMatch.tap()
      app.secureTextFields.firstMatch.typeText((environment["DALIL_TEST_PASSWORD"] ?? "") + "\n")
      if app.buttons["Sign In"].exists { app.buttons["Sign In"].tap() }
      XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20), "signed in")
      sleep(2)
    }
    app.terminate()
    app.launchArguments = ["-AppleLanguages", "(\(language))"]
    app.launchEnvironment = hooks
    app.launch()
  }

  @MainActor
  private func checkKeyboard(_ name: String, language: String) {
    let write = app.buttons[language == "ar" ? "اكتب رسالة" : "Write a message"]
    XCTAssertTrue(write.waitForExistence(timeout: 15))
    write.tap()
    let keyboard = app.keyboards.firstMatch
    XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "turn off the simulator's hardware keyboard")
    sleep(2)
    snap(name)
    XCTAssertLessThanOrEqual(app.buttons[language == "ar" ? "إرسال" : "Send"].frame.maxY, keyboard.frame.minY)
    XCTAssertGreaterThanOrEqual(app.buttons[language == "ar" ? "محادثة جديدة" : "New chat"].frame.minY, 20)
  }

  private func snapSeries(_ name: String) {
    for index in 1...7 {
      sleep(2)
      snap("\(name)-\(index)")
    }
  }

  private func snap(_ name: String) {
    try? XCUIScreen.main.screenshot().pngRepresentation
      .write(to: URL(fileURLWithPath: shots).appendingPathComponent("\(name).png"))
  }
}
