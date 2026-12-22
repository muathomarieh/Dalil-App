//
//  OpenUserProfileAction.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import SwiftUI

extension EnvironmentValues {
  /// Opens a traveler's profile from anywhere an author appears (posts, comments, reviews).
  /// `RootScreen` pushes `.userProfile`, or `.profile` for the signed-in user.
  @Entry var openUserProfile: @MainActor (String) -> Void = { _ in }
}
