//
//  GoogleSignInClient.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import GoogleSignIn
import UIKit

/// The only file that imports the Google SDK. Wraps `GIDSignIn.sharedInstance` (configured once
/// with `AppConfig.googleClientID`) and presents from the top-most view controller.
final class GoogleSignInClient: GoogleSignInProviding {

  // MARK: - Properties
  let isAvailable: Bool

  // MARK: - Init
  /// `clientID` `nil` → `isAvailable == false`; nothing is configured and sign-in throws `.notConfigured`.
  init(clientID: String?) {
    if let clientID {
      GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
      isAvailable = true
    } else {
      isAvailable = false
    }
  }

  // MARK: - GoogleSignInProviding
  func signIn(hashedNonce: String?) async throws -> GoogleCredential {
    guard isAvailable else { throw GoogleSignInError.notConfigured }
    guard let presenter = Self.topViewController() else { throw GoogleSignInError.noPresenter }
    do {
      let result = try await GIDSignIn.sharedInstance.signIn(
        withPresenting: presenter, hint: nil, additionalScopes: nil, nonce: hashedNonce
      )
      guard let idToken = result.user.idToken?.tokenString else { throw GoogleSignInError.missingToken }
      return GoogleCredential(idToken: idToken, accessToken: result.user.accessToken.tokenString)
    } catch GIDSignInError.canceled {
      throw GoogleSignInError.cancelled
    }
  }

  @discardableResult
  func handle(_ url: URL) -> Bool {
    isAvailable && GIDSignIn.sharedInstance.handle(url)
  }

  // MARK: - Helpers
  /// The sign-in screen is itself presented (full-screen cover), so walk up to the top-most controller.
  private static func topViewController() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first(where: \.isKeyWindow)
    var top = window?.rootViewController
    while let presented = top?.presentedViewController, !presented.isBeingDismissed {
      top = presented
    }
    return top
  }
}
