//
//  ToggleRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 10/02/2026.
//

import SwiftUI

struct ToggleRow: View {
  
  // MARK: - Properties
  let icon: String
  let title: String
  @Binding var isOn: Bool
  let accent: Color = .orangePrime
  
  // MARK: - Body
  var body: some View {
    
    HStack(spacing: 15) {
      ZStack {
        Circle().fill(.mediumSlate).frame(width: 38, height: 38)
        Image(systemName: icon).foregroundColor(accent)
      }
      
      Text(title)
        .font(.system(size: 17, weight: .medium))
        .foregroundColor(.primary)
      
      Spacer()
      
      Toggle("", isOn: $isOn)
        .toggleStyle(SwitchToggleStyle(tint: accent))
        .labelsHidden()
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    
  }
}
