//
//  AuthUser.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

/// Backend-agnostic signed-in identity, returned by `AuthenticationServiceProtocol`.
struct AuthUser: Equatable {
  let id: String
  let email: String?
}
