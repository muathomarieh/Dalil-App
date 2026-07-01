struct ToggleRow: View {
  let icon: String
  let title: String
  @Binding var isOn: Bool
  let accent: Color = .orangePrime
  let iconBg: Color
  
  var body: some View {
    HStack(spacing: 15) {
      ZStack {
        Circle().fill(iconBg).frame(width: 38, height: 38)
        Image(systemName: icon).foregroundColor(accent)
      }
      
      Text(title)
        .font(.system(size: 17, weight: .medium))
        .foregroundColor(.white)
      
      Spacer()
      
      Toggle("", isOn: $isOn)
        .toggleStyle(SwitchToggleStyle(tint: accent))
        .labelsHidden()
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
  }
}