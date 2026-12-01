//
//  DeviceInfo.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import UIKit

/// App and device details attached to bug reports.
struct DeviceInfo: Hashable, Sendable {
  let appVersion: String
  let osVersion: String
  let deviceModel: String

  /// e.g. "1.0 (1)", "iOS 26.5", "iPhone18,1" (the simulator reports the simulated model).
  static var current: DeviceInfo {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    let device = UIDevice.current
    return DeviceInfo(
      appVersion: "\(version) (\(build))",
      osVersion: "\(device.systemName) \(device.systemVersion)",
      deviceModel: modelIdentifier
    )
  }

  private static var modelIdentifier: String {
    if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
      return simulated
    }
    var systemInfo = utsname()
    uname(&systemInfo)
    return withUnsafeBytes(of: &systemInfo.machine) { buffer in
      String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
    }
  }
}
