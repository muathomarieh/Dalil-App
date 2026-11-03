//
//  APIUploadRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Two-step upload: ask the server for a ticket, then `PUT` the raw bytes to `uploadURL`.
final class APIUploadRepository: UploadRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func upload(_ image: ImageUpload, kind: UploadKind) async throws -> String {
    guard image.data.count <= ImageUpload.maxBytes else {
      throw DataError.validation(reason: "Images must be 10 MB or smaller.")
    }

    let request = CreateUploadRequestDTO(kind: kind.rawValue, contentType: image.contentType.rawValue)
    let ticket = try await client.send(UploadEndpoints.create(request))
    guard let uploadURL = URL(string: ticket.uploadURL) else { throw DataError.decoding }

    try await client.upload(image.data, to: uploadURL, method: ticket.method, headers: ticket.headers)
    return ticket.publicURL
  }
}
