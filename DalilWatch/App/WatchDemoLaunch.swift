//
//  WatchDemoLaunch.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

#if DEBUG
import Foundation

/// DEBUG-only launch hooks for demos and screenshots, like the iPhone's `StoreDemoLaunch`. Pass them
/// as `SIMCTL_CHILD_*` to `xcrun simctl launch`:
/// - `DALIL_DEMO_VOICE`: a question the oryx answers on launch (skips the microphone).
/// - `DALIL_DEMO_SCREEN=voice`: opens the voice guide listening.
/// - `DALIL_DEMO_AUDIO`: path of a WAV question sent through transcription instead of the microphone.
enum WatchDemoLaunch {
  private static var environment: [String: String] { ProcessInfo.processInfo.environment }

  static var voiceQuestion: String? { environment["DALIL_DEMO_VOICE"] }
  static var screen: String? { environment["DALIL_DEMO_SCREEN"] }
  static var audio: Data? { environment["DALIL_DEMO_AUDIO"].flatMap { FileManager.default.contents(atPath: $0) } }
}
#endif
