struct AuthenticationTabView: View {
  
  // MARK: - Properties
  @Binding var selectedTab: AuthTab
  @Namespace var animation
  
  // MARK: - Body
  var body: some View {
    
    HStack(spacing: 40) {
      
      ForEach(AuthTab.allCases) { tab in
        Button(action: {
          withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            selectedTab = tab
          }
        }) {
          VStack(spacing: 8) {
            Text(tab.rawValue)
              .font(.system(size: 18, weight: .semibold))
              .foregroundStyle(selectedTab == tab ? Color.primary : Color.secondary)
            
            if selectedTab == tab {
              Rectangle()
                .fill(.primaryCoral)
                .frame(height: 3)
                .matchedGeometryEffect(id: "Tab", in: animation)
            } else {
              Rectangle()
                .fill(Color.clear)
                .frame(height: 3)
            }
          }
        }
      }
      
      Spacer()
    }
    .padding(.horizontal)
    .padding(.top, 24)
    
  }
}