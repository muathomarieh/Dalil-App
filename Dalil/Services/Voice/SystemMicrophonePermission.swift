//
//  SystemMicrophonePermission.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import AVFoundation

/// `MicrophonePermissionProviding` over `AVAudioApplication` (NSMicrophoneUsageDescription).
struct SystemMicrophonePermission: MicrophonePermissionProviding {

  var status: MicrophonePermission {
    switch AVAudioApplication.shared.recordPermission {
    case .granted: .granted
    case .denied: .denied
    default: .undetermined
    }
  }

  func request() async -> Bool {
    await AVAudioApplication.requestRecordPermission()
  }
}
