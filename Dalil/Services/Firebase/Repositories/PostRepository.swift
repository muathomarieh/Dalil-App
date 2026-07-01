//
//  PostRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//


//
//  PostRepository.swift
//  Heritage Explorer
//
//  Handles all post data operations with Firestore
//

import Foundation
import FirebaseFirestore

class PostRepository: PostRepositoryProtocol {
    
    private let database: Firestore
    private let collectionName = "posts"
    
    init(database: Firestore) {
        self.database = database
    }
    
    // MARK: - Create
    
    func create(_ post: Post) async throws -> String {
        let collection = database.collection(collectionName)
        let documentRef = try collection.addDocument(from: post)
        return documentRef.documentID
    }
    
    // MARK: - Read
    
    func get(id: String) async throws -> Post {
        let document = try await database.collection(collectionName).document(id).getDocument()
        
        guard let post = try? document.data(as: Post.self) else {
            throw RepositoryError.notFound
        }
        
        return post
    }
    
    func getAll() async throws -> [Post] {
        let snapshot = try await database.collection(collectionName)
            .order(by: "createdAt", descending: true)
            .getDocuments()
        
        return snapshot.documents.compactMap { try? $0.data(as: Post.self) }
    }
    
    func getByUser(userId: String) async throws -> [Post] {
        let snapshot = try await database.collection(collectionName)
            .whereField("userId", isEqualTo: userId)
            .order(by: "createdAt", descending: true)
            .getDocuments()
        
        return snapshot.documents.compactMap { try? $0.data(as: Post.self) }
    }
    
    func getByPlace(placeId: String) async throws -> [Post] {
        let snapshot = try await database.collection(collectionName)
            .whereField("placeId", isEqualTo: placeId)
            .order(by: "createdAt", descending: true)
            .getDocuments()
        
        return snapshot.documents.compactMap { try? $0.data(as: Post.self) }
    }
    
    // MARK: - Update
    
    func update(_ post: Post) async throws {
        guard let postId = post.id else {
            throw RepositoryError.invalidData
        }
        
        var updatedPost = post
        updatedPost.updatedAt = Date()
        
        try database.collection(collectionName).document(postId).setData(from: updatedPost, merge: true)
    }
    
    // MARK: - Delete
    
    func delete(id: String) async throws {
        try await database.collection(collectionName).document(id).delete()
    }
}