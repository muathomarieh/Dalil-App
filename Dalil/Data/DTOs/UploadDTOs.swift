//
//  UploadDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Body of `POST /uploads`.
nonisolated struct CreateUploadRequestDTO: Encodable, Sendable {
  let kind: String
  let contentType: String
}

/// Response of `POST /uploads`: where to `PUT` the bytes, and the URL to use afterwards.
nonisolated struct UploadTicketDTO: Codable, Sendable {
  let uploadURL: String
  let method: String
  let headers: [String: String]
  let publicURL: String
}
