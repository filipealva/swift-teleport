// Demonstrates: preloading a heavy component offscreen. The WKWebView is mounted at app
// launch in a Portal (see RootView) and renders offscreen until this screen's host appears.
// When you open this tab it teleports in instantly — already initialized, with its JS clock
// well ahead of zero — instead of starting fresh.
import SwiftUI
import Teleport

struct PreloadingDemo: View {
  var body: some View {
    VStack(spacing: 20) {
      DemoHeader(
        title: "Preloading",
        subtitle: "The web view below was created and started loading the moment the app launched. It teleports into this host fully warmed up — note the clock is already past zero."
      )

      ZStack {
        SlotOutline(label: "PortalHost(\"preloaded\")", color: .indigo)
        // Note: clipping belongs on the Portal *content* (see RootView) — teleported content is
        // positioned over the host, not inside it, so a clip here would not apply to it.
        PortalHost("preloaded")
          .padding(6)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      Text("Leave and return — its state (and the text you type) is preserved offscreen.")
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .padding()
  }
}

#Preview {
  PreloadingDemo()
}
