import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mavio")
                .font(.largeTitle.weight(.semibold))
            Text("MavioNetwork wiring host")
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
