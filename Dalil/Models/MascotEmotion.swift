//
//  MascotEmotion.swift
//  Dalil
//
//  Created by Muath Omarieh on 13/11/2026.
//

import Foundation

/// The oryx mascot's mood. Raw values match the `emotion` enum in `dalil.riv`.
nonisolated enum MascotEmotion: String, CaseIterable, Sendable {
  case idle
  case happy
  case sad
  case thinking
  case listening
}
