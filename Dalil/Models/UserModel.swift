//
//  UserModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import SwiftUI

struct UserModel: Identifiable, Codable {
  var id: String?
  let email: String
  let userType: UserType
  var displayName: String
  var bio: String
  var avatarURL: String?
  var stats: UserStats
  var settings: UserSettings
  let createdAt: Date
  var updatedAt: Date
  var achievementsIDs: [String]
  var likedPostIDs: [String]
  
  var viewID: String {
    id ?? UUID().uuidString
  }
}

struct UserStats: Codable {
  var level: Int
  var currentXP: Int
  var currentTitle: String
  var stampsCollected: Int
  var placesVisited: Int
}

struct UserSettings: Codable {
  var notificationsEnabled: Bool
  var emailNotifications: Bool
  var pushNotifications: Bool
  var locationSharing: Bool
  var language: String
  var isDarkTheme: Bool
}

enum AuthTab: String, CaseIterable, Identifiable {
  case login = "Login"
  case register = "Register"
  var id: String { rawValue }
}

enum UserType:  String, CaseIterable, Identifiable, Codable {
  case Traveler
  case Business
  var id: String { rawValue }
}




