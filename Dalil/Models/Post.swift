struct Post: Identifiable, Codable {
  @DocumentID var id: String?
  let userId: String
  var userProfile: PostUserProfile
  let placeId: String?
  let placeName: String?
  let location: String?
  var content: PostContent
  var likesCount: Int
  let createdAt: Date
  var updatedAt: Date
}

struct PostUserProfile: Codable {
  let userId: String
  let displayName: String
  let username: String
  let avatarURL: String?
  let level: Int
}

struct PostContent: Codable {
  let title: String
  let hashtags: [String]
  let description: String
}