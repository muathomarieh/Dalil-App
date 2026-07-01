//
//  AchievementRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//


//
//  AchievementRepository.swift
//  Heritage Explorer
//
//  Handles all achievement data operations with Firestore
//

import Foundation
import FirebaseFirestore

class AchievementRepository: AchievementRepositoryProtocol {
    
    private let database: Firestore
    private let collectionName = "achievements"
    
    init(database: Firestore) {
        self.database = database
    }
    
    // MARK: - Read All
    
    func getAll() async throws -> [Achievement] {
        let snapshot = try await database.collection(collectionName)
            .getDocuments()
        
        return snapshot.documents.compactMap { try? $0.data(as: Achievement.self) }
    }
    
    // MARK: - Read Single
    
    func get(id: String) async throws -> Achievement {
        let document = try await database.collection(collectionName).document(id).getDocument()
        
        guard let achievement = try? document.data(as: Achievement.self) else {
            throw RepositoryError.notFound
        }
        
        return achievement
    }
    
    // MARK: - Read Multiple
    
    func getMultiple(ids: [String]) async throws -> [Achievement] {
        guard !ids.isEmpty else { return [] }
        
        // Firestore 'in' queries are limited to 10 items
        let chunks = ids.chunked(into: 10)
        var achievements: [Achievement] = []
        
        for chunk in chunks {
            let snapshot = try await database.collection(collectionName)
                .whereField(FieldPath.documentID(), in: chunk)
                .getDocuments()
            
            let chunkAchievements = snapshot.documents.compactMap { try? $0.data(as: Achievement.self) }
            achievements.append(contentsOf: chunkAchievements)
        }
        
        return achievements
    }
}

// MARK: - Array Extension

extension Array {
    func chunked(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0 ..< Swift.min($0 + size, count)])
        }
    }
}