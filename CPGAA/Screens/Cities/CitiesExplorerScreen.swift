import SwiftUI

struct CitiesExplorerScreen: View {
  
  // MARK: - Private Properties
  @State private var viewModel = CitiesExplorerViewModel()
  @State private var selectedCity: City?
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
              ForEach(viewModel.filteredCities) { city in
                Button {
                  selectedCity = city
                } label: {
                  CityCard(city: city)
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
    
  }
}

// MARK: - Preview
#Preview {
  CitiesExplorerScreen()
}
