// Demonstrates: state-preserving teleport. The live card keeps its running timer and the
// text you typed as it moves between the inline slot and the bottom host — because the same
// hosting controller instance is re-parented, not recreated.
import SwiftUI
import Teleport

struct TeleportStateDemo: View {
  @State private var inBottomHost = false

  var body: some View {
    VStack(spacing: 20) {
      DemoHeader(
        title: "Teleport (preserve state)",
        subtitle: "Type into the card and watch the timer, then teleport it. The instance — and all its state — survives the move."
      )

      Button {
        withAnimation(.snappy) { inBottomHost.toggle() }
      } label: {
        Label(
          inBottomHost ? "Bring it back inline" : "Teleport to the bottom host",
          systemImage: "arrow.up.arrow.down.circle.fill"
        )
        .frame(maxWidth: .infinity)
      }
      .buttonStyle(.borderedProminent)

      ZStack {
        SlotOutline(label: "Inline slot")
        Portal("live-card", hostName: inBottomHost ? "state.bottom" : nil, alignment: nil) {
          LiveCardView(title: "Live Card")
        }
      }
      .frame(height: 170)

      Spacer()
    }
    .padding()
    .overlay(alignment: .bottom) {
      ZStack {
        SlotOutline(label: "PortalHost(\"state.bottom\")", color: .pink)
        PortalHost("state.bottom")
      }
      .frame(height: 190)
      .padding()
    }
  }
}

#Preview {
  TeleportStateDemo().portalProvider()
}
