struct SettingRow: View {
  let icon: String
  let title: String
  var value: String? = nil
  var textColor: Color = .primary
  let accent: Color = .orangePrime
  let iconBg: Color
  var showChevron: Bool = true
  
  var body: some View {
    HStack(spacing: 15) {
      ZStack {
        Circle().fill(iconBg).frame(width: 38, height: 38)
        Image(systemName: icon).foregroundColor(accent)
      }
      
      Text(title)
        .font(.system(size: 17, weight: .medium))
        .foregroundColor(textColor)
      
      Spacer()
      
      if let value = value {
        Text(value).foregroundColor(.gray)
      }
      
      if showChevron {
        Image(systemName: "chevron.right")
          .font(.system(size: 14, weight: .bold))
          .foregroundColor(.gray.opacity(0.5))
      }
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
  }
}
