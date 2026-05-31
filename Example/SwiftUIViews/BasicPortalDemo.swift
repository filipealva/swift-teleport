// Demonstrates: Portal + PortalHost + local fallback. Flip the toggle to teleport content
// from its local slot into a host pinned to the top of the screen, and back.
import SwiftUI
import Teleport

struct BasicPortalDemo: View {
  @State private var teleported = false

  var body: some View {
    VStack(spacing: 20) {
      DemoHeader(
        title: "Portal",
        subtitle: "A Portal renders its content into a named host elsewhere in the tree. With no host it falls back to rendering locally."
      )

      Toggle("Teleport into the top host", isOn: $teleported.animation(.snappy))
        .padding(.horizontal, 4)

      ZStack {
        SlotOutline(label: "Portal's local slot")
        Portal(hostName: teleported ? "basic.top" : nil, alignment: nil) {
          Badge(
            text: teleported ? "Teleported to the top host" : "Rendering locally",
            systemImage: teleported ? "arrow.up.circle.fill" : "house.fill",
            color: teleported ? .purple : .blue
          )
          .padding(8)
        }
      }
      .frame(height: 90)

      Spacer()
    }
    .padding()
    .overlay(alignment: .top) {
      ZStack {
        SlotOutline(label: "PortalHost(\"basic.top\")", color: .purple)
        PortalHost("basic.top")
      }
      .frame(height: 110)
      .padding(.horizontal)
    }
  }
}

#Preview {
  BasicPortalDemo().portalProvider()
}
