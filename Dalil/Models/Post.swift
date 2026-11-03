//
//  Post.swift
//  Dalil
//
//  Created by Muath Omarieh on 12/02/2026.
//

import SwiftUI

struct Post: Identifiable, Codable {
  var id: String?
  let userId: String
  var userProfile: UserModel
  let placeId: String?
  let placeName: String?
  let location: String?
  var content: PostContent
  var likesCount: Int
  let createdAt: Date
  var updatedAt: Date
}

struct PostContent: Codable {
  let title: String
  let hashtags: [String]
  let description: String
}
