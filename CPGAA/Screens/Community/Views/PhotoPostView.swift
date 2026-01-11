struct PhotoPostView: View {
  let post: TravelPost
  let url: String
  
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      
      ZStack(alignment: .bottomLeading) {
        AsyncImage(url: URL(string: url)) { phase in
          switch phase {
          case .success(let image):
            image
              .resizable()
              .aspectRatio(contentMode: .fill)
          default:
            Image(.petra5)
              .resizable()
          }
        }
        .frame(height: 220)
        .clipped()
        
      }
      
      VStack(alignment: .leading, spacing: 6) {
        if let title = post.title {
          Text(title)
            .font(.headline)
            .foregroundColor(.black)
            .fixedSize(horizontal: false, vertical: true)
        }
        
        if !post.tags.isEmpty {
          HStack {
            ForEach(post.tags, id: \.self) { tag in
              Text("#\(tag)")
                .font(.caption2)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.orange.opacity(0.15))
                .foregroundColor(.orange)
                .cornerRadius(4)
            }
          }
        }
        
        HStack {
          Circle()
            .fill(Color.gray.opacity(0.3))
            .frame(width: 24, height: 24)
            .overlay(Image(systemName: post.authorImage).font(.caption))
          
          Text(post.authorName)
            .font(.caption)
            .foregroundColor(.gray)
          
          Spacer()
          
          Image(systemName: "heart.fill")
            .foregroundColor(.red)
            .font(.caption)
        }
        .padding(.top, 4)
      }
      .padding([.horizontal, .bottom], 12)
    }
  }
}