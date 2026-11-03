//
//  SignInAction.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Asks `RootScreen` to present the sign-in flow. Read it with `@Environment(\.requestSignIn)`
/// and call it like a function: `requestSignIn()`.
struct SignInAction {
  private let action: () -> Void

  init(_ action: @escaping () -> Void) {
    self.action = action
  }

  func callAsFunction() {
    action()
  }
}

extension EnvironmentValues {
  @Entry var requestSignIn = SignInAction {}
}
