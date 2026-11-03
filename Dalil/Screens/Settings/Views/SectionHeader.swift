//
//  SectionHeader.swift
//  Dalil
//
//  Created by Muath Omarieh on 10/02/2026.
//

import SwiftUI

struct SectionHeader: View {
  
  // MARK: - Properties
  let title: String
  let color: Color
  
  // MARK: - Body
  var body: some View {
    Text(title)
      .font(.system(size: 12, weight: .bold))
      .foregroundColor(color)
      .tracking(1.5)
      .padding(.leading, 8)
  }
  
}
