//
//  SettingRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 10/02/2026.
//

import SwiftUI

struct SettingRow: View {
  
  // MARK: - Properties
  let icon: String
  let title: String
  var value: String?
  var textColor: Color
  let accent: Color
  var showChevron: Bool
  var onLanguageChange: ((String) -> Void)? = nil
  let languages = ["English", "Arabic"]
  
  // MARK: - Private Properties
  @State private var selectedLanguage: String
  
  
  init(icon: String, title: String, value: String? = nil, textColor: Color = .primary, accent: Color = .orangePrime, showChevron: Bool = true, onLanguageChange: ((String) -> Void)? = nil) {
    self.icon = icon
    self.title = title
    self.value = value
    self.textColor = textColor
    self.accent = accent
    self.showChevron = showChevron
    self.selectedLanguage = value ?? "English"
    self.onLanguageChange = onLanguageChange
  }
  
  // MARK: - Body
  var body: some View {
    
    HStack(spacing: 15) {
      ZStack {
        Circle().fill(.mediumSlate).frame(width: 38, height: 38)
        Image(systemName: icon).foregroundColor(accent)
      }
      
      Text(title)
        .font(.system(size: 17, weight: .medium))
        .foregroundColor(textColor)
      
      Spacer()
      
      if let onLanguageChange = onLanguageChange {
        Picker("Language", selection: $selectedLanguage) {
          ForEach(languages, id: \.self) { language in
            Text(language).tag(language)
          }
        }
        .pickerStyle(.segmented)
        .onChange(of: selectedLanguage) { oldValue, newValue in
          onLanguageChange(newValue)
        }
      } else if showChevron {
        Image(systemName: "chevron.right")
          .font(.system(size: 14, weight: .bold))
          .foregroundColor(.gray.opacity(0.5))
      }
      
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    
  }
}
