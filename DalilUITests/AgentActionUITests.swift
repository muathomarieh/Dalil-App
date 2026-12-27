//
//  AgentActionUITests.swift
//  DalilUITests
//
//  Created by Muath Omarieh on 23/12/2026.
//

import XCTest

/// The AI guide does what it's asked: a question typed in the chat or asked of the floating oryx opens
/// a place, a screen, or the post or review editor with a draft. Nothing is posted. Needs the live backend and an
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

  /// The chat is a tab: no back button, its own oryx only, and the conversation is still there after another tab.
  @MainActor
  func testChatTab() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] == "1", "in-memory build only")
    for language in ["en", "ar"] {
      let isArabic = language == "ar"
      launch(["DALIL_DEMO_CHAT": "How old is Petra?"], language: language)
      let tab = app.tabBars.buttons[isArabic ? "اسأل دليل" : "Ask Dalil"]
      let oryx = app.buttons[isArabic ? "المرشد الصوتي" : "Voice guide"]
      XCTAssertTrue(tab.waitForExistence(timeout: 15))
      XCTAssertTrue(oryx.waitForExistence(timeout: 5))
      snap("tab-explore-\(language)")
      tab.tap()
      let question = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'How old is Petra?'")).firstMatch
      XCTAssertTrue(question.waitForExistence(timeout: 10))
      XCTAssertTrue(oryx.waitForNonExistence(timeout: 5), "the chat has its own oryx")
      XCTAssertFalse(app.buttons[isArabic ? "رجوع" : "Back"].exists)
      sleep(6)
      snap("tab-chat-\(language)")

      app.tabBars.buttons[isArabic ? "استكشف" : "Explore"].tap()
      XCTAssertTrue(oryx.waitForExistence(timeout: 5), "the floating oryx is back")
      tab.tap()
      XCTAssertTrue(question.waitForExistence(timeout: 5), "the conversation is kept")
      app.buttons[isArabic ? "محادثة جديدة" : "New chat"].tap()
      XCTAssertTrue(question.waitForNonExistence(timeout: 5))
      sleep(2)
      snap("tab-greeting-\(language)")
      checkKeyboard("tab-keyboard-\(language)", language: language)
    }
  }

  /// "Review Petra…" opens the review editor filled in, wherever it was said; nothing is saved. In-memory build only.
  @MainActor
  func testReviewDrafts() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] == "1", "in-memory build only")
    let request = "Review Petra, 4 stars: The Siq was quiet at dawn."
    let hooks = [
      "review-chat": ["DALIL_DEMO_ROUTE": "chat", "DALIL_DEMO_CHAT": request],
      "review-place-chat": ["DALIL_DEMO_ROUTE": "chat:petra", "DALIL_DEMO_CHAT": request],
      "review-voice": ["DALIL_DEMO_VOICE": request],
      "review-place-voice": ["DALIL_DEMO_ROUTE": "detail:petra", "DALIL_DEMO_VOICE": request],
    ]
    for (name, hook) in hooks.sorted(by: { $0.key < $1.key }) {
      launch(hook)
      XCTAssertTrue(app.navigationBars["Write a review"].waitForExistence(timeout: 30), name)
      sleep(1)
      snap(name)
      XCTAssertTrue(app.buttons["4 stars"].isSelected, name)
      XCTAssertTrue(app.buttons["Save"].isEnabled, name)
      app.buttons["Cancel"].tap()
      sleep(1)
      snap("\(name)-cancelled")
      XCTAssertTrue(app.buttons["Write a review"].firstMatch.waitForExistence(timeout: 5), "\(name): nothing was saved")
    }
  }

  /// "Open Petra in AR" opens the AR view from the voice guide and from the chat. In-memory build only.
  @MainActor
  func testOpensAR() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] == "1", "in-memory build only")
    let hooks = [
      "ar-voice": ["DALIL_DEMO_VOICE": "Open Petra in AR"],
      "ar-place-voice": ["DALIL_DEMO_ROUTE": "detail:petra", "DALIL_DEMO_VOICE": "Open Petra in AR"],
      "ar-chat": ["DALIL_DEMO_ROUTE": "chat", "DALIL_DEMO_CHAT": "Open Petra in AR"],
    ]
    for (name, hook) in hooks.sorted(by: { $0.key < $1.key }) {
      launch(hook)
      XCTAssertTrue(app.staticTexts["The Treasury of Petra"].waitForExistence(timeout: 30), name)
      sleep(3)
      snap(name)
    }
  }

  /// Dragging the oryx only moves it, whether it rests or talks, and the panel's X closes the panel. In-memory build only.
  @MainActor
  func testOryxDragAndClose() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] == "1", "in-memory build only")
    launch(["DALIL_DEMO_ROUTE": "detail:petra", "DALIL_DEMO_VOICE": "How old is Petra?"])
    let oryx = app.buttons["Voice guide"]
    let close = app.buttons["Close"]
    let answer = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Here' AND label CONTAINS 'Petra'")).firstMatch
    XCTAssertTrue(answer.waitForExistence(timeout: 15), "the oryx answers")

    // Short, long and slow drags, while it answers.
    for (index, offset) in [CGVector(dx: -30, dy: -40), CGVector(dx: -250, dy: -200), CGVector(dx: 60, dy: 20)].enumerated() {
      drag(oryx, by: offset)
      snap("drag-answering-\(index)")
      XCTAssertTrue(answer.waitForExistence(timeout: 3), "drag \(index) keeps the answer")
      XCTAssertFalse(app.staticTexts["Listening…"].exists, "drag \(index) doesn't start listening")
    }

    XCTAssertTrue(close.isHittable)
    close.tap()
    sleep(1)
    snap("closed")
    XCTAssertFalse(close.exists, "X closes the panel")
    XCTAssertFalse(answer.exists)

    drag(oryx, by: CGVector(dx: 200, dy: 150))
    sleep(1)
    snap("drag-resting")
    XCTAssertFalse(close.exists, "a drag doesn't wake the oryx")
  }

  /// The panel's X closes it with the microphone open too: while listening, and while an answer is on screen.
  /// In-memory build only; the simulator app needs the microphone permission.
  @MainActor
  func testCloseWhileTheMicrophoneIsOpen() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] == "1", "in-memory build only")
    launch(["DALIL_DEMO_ROUTE": "detail:petra"])
    let oryx = app.buttons["Voice guide"]
    let close = app.buttons["Close"]
    XCTAssertTrue(oryx.waitForExistence(timeout: 15))
    if close.waitForExistence(timeout: 2) { close.tap() } // the first-launch hello
    sleep(1)
    for round in 0..<3 {
      oryx.tap()
      XCTAssertTrue(close.waitForExistence(timeout: 5), "round \(round)")
      sleep(UInt32(round))
      snap("listening-\(round)")
      let tapped = Date()
      close.tap()
      XCTAssertTrue(close.waitForNonExistence(timeout: 2), "round \(round): X stops listening")
      XCTAssertLessThan(Date().timeIntervalSince(tapped), 3, "round \(round): at once, whatever the audio hardware does")
      snap("listening-closed-\(round)")
    }
  }

  /// With "Hey Dalil" on, the microphone opens at launch. Tapping works as soon as it is open, even when the
  /// phone's speech model isn't ready (or never gets ready).
  @MainActor
  func testTapWithTheWakeWordOn() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] == "1", "in-memory build only")
    launch(["DALIL_DEMO_ROUTE": "detail:petra"], arguments: ["-voiceGuide.wakeWord", "YES"])
    let oryx = app.buttons["Voice guide"]
    let close = app.buttons["Close"]
    let listening = app.staticTexts["Listening…"]
    XCTAssertTrue(oryx.waitForExistence(timeout: 15))
    snap("wake-launch")
    for round in 0..<2 {
      oryx.tap()
      let isListening = listening.waitForExistence(timeout: 20)
      snap("wake-tap-\(round)")
      XCTAssertTrue(isListening, "round \(round): a tap listens")
      guard isListening else { return }
      close.tap()
      XCTAssertTrue(close.waitForNonExistence(timeout: 2), "round \(round): X stops listening")
    }
  }

  /// The oryx and a place's narration don't talk at the same time: playing the narration ends the oryx's
  /// turn, and tapping the oryx pauses the narration. In-memory build with a narration only.
  @MainActor
  func testNarrationAndOryxTakeTurns() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] == "1", "in-memory build only")
    launch(["DALIL_DEMO_ROUTE": "detail:petra"], arguments: ["-voiceGuide.wakeWord", "YES"])
    let oryx = app.buttons["Voice guide"]
    let close = app.buttons["Close"]
    let listening = app.staticTexts["Listening…"]
    let listen = app.buttons["Listen to the description"]
    let pause = app.buttons["Pause narration"]
    XCTAssertTrue(oryx.waitForExistence(timeout: 15))
    try XCTSkipUnless(listen.waitForExistence(timeout: 5), "the place has no narration")
    if close.waitForExistence(timeout: 2) { close.tap() } // the first-launch hello

    for round in 0..<2 {
      oryx.tap()
      XCTAssertTrue(listening.waitForExistence(timeout: 20), "round \(round): a tap listens")
      XCTAssertTrue(listen.waitForExistence(timeout: 3), "round \(round): the narration is paused")
      listen.tap()
      XCTAssertTrue(pause.waitForExistence(timeout: 5), "round \(round): the narration plays")
      XCTAssertTrue(close.waitForNonExistence(timeout: 2), "round \(round): the oryx stops listening")
      sleep(9)
      snap("narration-\(round)")
      XCTAssertFalse(close.exists, "round \(round): it doesn't answer the narrator")
      XCTAssertTrue(pause.exists, "round \(round): the narration goes on")
    }
    oryx.tap()
    XCTAssertTrue(listening.waitForExistence(timeout: 20))
    XCTAssertTrue(listen.waitForExistence(timeout: 3))
    snap("narration-asking")
  }

  /// A place's photo and title scroll away, its tabs stay on screen, and each section opens at its top.
  @MainActor
  func testDetailsPageScrolls() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["DALIL_TEST_OFFLINE"] != nil, "Needs an app built without a server.")
    for (language, tabs) in [("en", ["About", "Reviews", "AR View", "More"]), ("ar", ["نبذة", "المراجعات", "الواقع المعزّز", "المزيد"])] {
      launch(["DALIL_DEMO_ROUTE": "detail:petra"], language: language)
      let about = app.buttons[tabs[0]]
      XCTAssertTrue(about.waitForExistence(timeout: 15))
      sleep(2)
      snap("details-\(language)-top")
      let top = about.frame.minY
      let low = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
      low.press(forDuration: 0.05, thenDragTo: low.withOffset(CGVector(dx: 0, dy: -260)), withVelocity: .slow, thenHoldForDuration: 0.3)
      snap("details-\(language)-middle")
      app.swipeUp()
      sleep(1)
      snap("details-\(language)-scrolled")
      let pinned = about.frame.minY
      XCTAssertLessThan(pinned, 200, "\(language): the tabs stay under the navigation bar")
      XCTAssertGreaterThan(pinned, 60)
      for (index, tab) in tabs.enumerated().reversed() {
        app.buttons[tab].tap()
        sleep(2)
        snap("details-\(language)-tab\(index)")
        XCTAssertEqual(about.frame.minY, pinned, accuracy: 2, "\(language): \(tab) keeps the tabs in place")
      }
      app.swipeDown(velocity: .fast)
      app.swipeDown(velocity: .fast)
      sleep(2)
      snap("details-\(language)-back")
      XCTAssertEqual(about.frame.minY, top, accuracy: 2, "\(language): the photo comes back")
      app.terminate()
    }
  }

  // MARK: - Helpers

  /// Launches with the demo hooks, signing in first when the app is signed out.
  private func launch(_ hooks: [String: String], language: String = "en", arguments: [String] = []) {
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
    app.launchArguments = ["-AppleLanguages", "(\(language))"] + arguments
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

    // The button, a tap above the text field and a swipe down all close it.
    let above = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
    let middle = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
    let closes: [(String, () -> Void)] = [
      ("button", { self.app.buttons[language == "ar" ? "إخفاء لوحة المفاتيح" : "Hide keyboard"].tap() }),
      ("tap", { above.tap() }),
      ("swipe", { above.press(forDuration: 0.05, thenDragTo: above.withOffset(CGVector(dx: 0, dy: 500))) }),
      ("swipe on the text", { middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 500))) })
    ]
    for (how, close) in closes {
      if !keyboard.exists { write.tap() }
      XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
      sleep(1)
      close()
      XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "\(name): closes with a \(how)")
      sleep(1)
    }
    snap("\(name)-closed")
  }

  @MainActor
  private func drag(_ element: XCUIElement, by offset: CGVector) {
    let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: start.withOffset(offset), withVelocity: .slow, thenHoldForDuration: 0.1)
    sleep(1)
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
