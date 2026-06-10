// Demonstrates: the demo menu, plus the offscreen preload mount that keeps a WKWebView warm
// from launch (see PreloadingDemo). The whole tree is wrapped in .portalProvider() by the
// SceneDelegate, which installs the default "root" host.
import SwiftUI
import Teleport

struct RootView: View {
  /// Programmatic navigation so DEMO_AUTODRIVE=preload can push the preloading demo
  /// for headless verification.
  @State private var path = NavigationPath()

  var body: some View {
    ZStack {
      NavigationStack(path: $path) {
        List {
          Section("SwiftUI") {
            DemoLink("Portal", systemImage: "square.on.square",
                     detail: "Render content into a named host, with local fallback") {
              BasicPortalDemo()
            }
            DemoLink("Teleport (preserve state)", systemImage: "bolt.fill",
                     detail: "Move a live instance without losing its state") {
              TeleportStateDemo()
            }
            DemoLink("Preloading", systemImage: "bolt.horizontal.fill",
                     detail: "Warm a heavy view offscreen, teleport it in instantly") {
              PreloadingDemo()
            }
            DemoLink("Modals", systemImage: "rectangle.portrait.on.rectangle.portrait.fill",
                     detail: "Host portals inside a presented modal") {
              ModalHostDemo()
            }
            DemoLink("usePortal", systemImage: "hand.raised.fill",
                     detail: "Host availability + removePortal") {
              RemovePortalDemo()
            }
          }
          Section("UIKit") {
            DemoLink("Shared-element transition", systemImage: "rectangle.expand.vertical",
                     detail: "Animated teleport between a feed and a full-screen host") {
              SharedTransitionDemo()
            }
          }
        }
        .navigationTitle("Teleport")
        .navigationDestination(for: String.self) { name in
          if name == "preloading" { PreloadingDemo() }
        }
      }
      .onAppear {
        guard ProcessInfo.processInfo.environment["DEMO_AUTODRIVE"] == "preload" else { return }
        // Push, pop, and push again so a recording captures the content arriving with the
        // push transition, leaving with the pop, and arriving once more.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { path.append("preloading") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { path.removeLast() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) { path.append("preloading") }
      }

      // Preloaded offscreen — created at launch, parked off the left edge until the
      // PreloadingDemo host mounts and pulls it in.
      // Rounding lives on the web view's own layer (see PreloadWebView) — a SwiftUI clipShape
      // here makes WebKit treat the parked view as non-viewable and defer loading the page,
      // which would defeat the preload.
      Portal(hostName: "preloaded", alignment: nil) {
        PreloadWebView()
      }
      .frame(width: 320, height: 480)
      .offset(x: -10_000)
      .allowsHitTesting(false)
    }
  }
}

/// A list row that pushes a demo screen.
private struct DemoLink<Destination: View>: View {
  let title: String
  let systemImage: String
  let detail: String
  @ViewBuilder let destination: Destination

  init(_ title: String, systemImage: String, detail: String, @ViewBuilder destination: () -> Destination) {
    self.title = title
    self.systemImage = systemImage
    self.detail = detail
    self.destination = destination()
  }

  var body: some View {
    NavigationLink {
      destination
    } label: {
      Label {
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
          Text(detail).font(.caption).foregroundStyle(.secondary)
        }
      } icon: {
        Image(systemName: systemImage)
      }
    }
  }
}

#Preview {
  RootView().portalProvider()
}
