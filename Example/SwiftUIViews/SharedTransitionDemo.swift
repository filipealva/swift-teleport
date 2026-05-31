// Demonstrates: bridging the UIKit SharedTransitionViewController into the SwiftUI tab.
import SwiftUI

struct SharedTransitionDemo: View {
  var body: some View {
    VStack(spacing: 0) {
      DemoHeader(
        title: "Shared-element transition",
        subtitle: "Tap a card to fly the same live view into a full-screen host, and tap again to fly it back."
      )
      .padding()

      SharedTransitionContainer()
        .ignoresSafeArea(edges: .bottom)
    }
  }
}

private struct SharedTransitionContainer: UIViewControllerRepresentable {
  func makeUIViewController(context: Context) -> SharedTransitionViewController {
    SharedTransitionViewController()
  }

  func updateUIViewController(_ uiViewController: SharedTransitionViewController, context: Context) {}
}

#Preview {
  SharedTransitionDemo()
}
