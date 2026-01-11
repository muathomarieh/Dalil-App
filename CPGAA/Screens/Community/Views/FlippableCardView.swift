struct FlippableCardView<Front: View, Back: View>: View {
  let decoration: Decoration
  let front: Front
  let back: Back
  
  @State private var isFlipped = false
  
  var body: some View {
    ZStack(alignment: .top) {
      
      ZStack {
        front
          .background(Color.white)
          .cornerRadius(16)
          .opacity(isFlipped ? 0 : 1)
        
        back
          .background(Color.white)
          .cornerRadius(16)
          .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
          .opacity(isFlipped ? 1 : 0)
      }
      .background(Color.white.cornerRadius(16))
      .shadow(color: Color.black.opacity(0.08), radius: 5, x: 0, y: 2)
      .padding(.top, 12)
      .rotation3DEffect(
        .degrees(isFlipped ? 180 : 0),
        axis: (x: 0, y: 1, z: 0),
        anchor: .center,
        perspective: 0.8
      )
      .onTapGesture {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
          isFlipped.toggle()
        }
      }
      
      decorationView
    }
    .rotationEffect(.degrees(Double.random(in: -2...2)))
  }
  
  @ViewBuilder
  var decorationView: some View {
    switch decoration {
    case .pin(let color):
      Image(systemName: "pin.fill")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(height: 24)
        .foregroundColor(color)
        .rotationEffect(.degrees(Double.random(in: -15...15)))
        .shadow(color: .black.opacity(0.2), radius: 1, x: 1, y: 1)
        .offset(x: 20, y: 0)
        .zIndex(1)
        .allowsHitTesting(false)
    case .tape:
      Rectangle()
        .fill(Color.yellow.opacity(0.4))
        .frame(width: 60, height: 15)
        .rotationEffect(.degrees(-3))
        .offset(y: 6)
        .zIndex(1)
        .allowsHitTesting(false)
      
    case .none:
      EmptyView()
    }
  }
}
