struct UserModel: Identifiable, Codable {
  @DocumentID var id: String?
  let email: String
  let userType: UserType // traveler or business
  var displayName: String
  var bio: String
  var avatarURL: String?
  var stats: UserStats
  var settings: UserSettings
  let createdAt: Date
  var updatedAt: Date
  var achievementsIDs: [String]
  var likedPostIDs: [String]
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
  var theme: String
}