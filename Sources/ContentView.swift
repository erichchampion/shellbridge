import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "hand.wave.fill")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(.tint)

            Text("Hello, world!")
                .font(.largeTitle.weight(.bold))

            Text("Shellbridge")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
        .padding(32)
        #if os(macOS)
        .frame(minWidth: 360, minHeight: 260)
        #endif
    }
}

#Preview {
    ContentView()
}
