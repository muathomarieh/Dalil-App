//
//  Stamp.swift
//  CPGAA
//
//  Created by Muath Omarieh on 30/01/2026.
//

import SwiftUI

struct Stamp: Identifiable, Hashable {
  let id = UUID()
  var name: String
  var colorHex: String
  var icon: String
  var isLocked: Bool
}
