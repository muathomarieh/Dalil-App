struct SectionHeader: View {
  let title: String
  let color: Color
  var body: some View {
    Text(title)
      .font(.system(size: 12, weight: .bold))
      .foregroundColor(color)
      .tracking(1.5)
      .padding(.leading, 8)
  }
}