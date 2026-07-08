import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            LoginRegistrationView()
                .toolbar(.hidden, for: .navigationBar)
        }
    }
}
