import SwiftUI

struct HomeExplorerScreen: View {
  
  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var homeViewModel: HomeViewModel = DependencyContainer.shared.makeHomeViewModel()
  @State private var searchText = ""
  
  // MARK: - Body
  var body: some View {
    
    ZStack {
      Color.darkSlate
      
      VStack(spacing: 0) {
        
        // MARK: - Header
        CitiesExplorerHeader()
        
        /// Search Bar - positioned below header
        SearchBar(text: $searchText)
          .padding(.horizontal, 20)
          .padding(.top, -40)
          .padding(.bottom)
        
        CategoriesView(selectedCategory: .constant(.Historical))
        
        ScrollView {
          VStack {
            HStack {
              Text("Ancient Cities")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(.primary)
              
              Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            
            /// Cities List
            LazyVStack(spacing: 16) {
              ForEach(homeViewModel.filteredPlaces) { place in
                Button {
                  guard let placeId = place.id else { return }
                  appViewModel.router.push(.detail(placeId: placeId))
                } label: {
                  CityCard(place: place)
                }
                .buttonStyle(PressableButtonStyle())
              }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
          }
          .padding(.top)
        }
        .scrollIndicators(.hidden)
        
      }
      
    }
    .ignoresSafeArea()
    .task {
      await homeViewModel.loadData()
    }
    
  }
}

// MARK: - Preview
#Preview {
  HomeExplorerScreen()
    .environment(DependencyContainer.shared.makeAppViewModel())
}
