//
//  CPGAAApp.swift
//  CPGAA
//
//  Created by Muath Omarieh on 08/01/2026.
//

import SwiftUI
import FirebaseCore

class AppDelegate: NSObject, UIApplicationDelegate {
  func application(_ application: UIApplication,
                   didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
    FirebaseApp.configure()
    return true
  }
}

@main
struct CPGAAApp: App {
  var body: some Scene {
    WindowGroup {
      RootScreen()
    }
  }
}

#Preview {
  RootScreen()
}
