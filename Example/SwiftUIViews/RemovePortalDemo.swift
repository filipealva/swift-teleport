// Demonstrates: usePortal — query host availability and imperatively remove a portal by
// name (the Swift equivalent of react-native-teleport's usePortal hook). removePortal is a
// one-shot hide of the currently-mounted instance.
import SwiftUI
import Teleport

struct RemovePortalDemo: View {
  @State private var showBanner = false
  @State private var bannerInstance = 0

  var body: some View {
    let portal = usePortal() // the default "root" host installed by PortalProvider

    VStack(spacing: 18) {
      DemoHeader(
        title: "usePortal",
        subtitle: "Check whether a host is mounted and remove portals by name."
      )

      LabeledContent("root host available") {
        Text(portal.isHostAvailable ? "yes" : "no")
          .foregroundStyle(portal.isHostAvailable ? .green : .secondary)
          .fontWeight(.semibold)
      }
      .padding()
      .background(.thinMaterial, in: .rect(cornerRadius: 12))

      Button {
        // Bump the identity so each tap mounts a *fresh* banner instance — removePortal hides the
        // current one (a one-shot hide), and a brand-new instance is unaffected by that.
        bannerInstance += 1
        withAnimation(.snappy) { showBanner = true }
      } label: {
        Label("Show banner in root overlay", systemImage: "flag.fill")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.borderedProminent)

      Button {
        portal.removePortal("banner")
      } label: {
        Label("removePortal(\"banner\")", systemImage: "xmark.circle")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.bordered)

      Text("removePortal hides the current banner. Tap “Show” again to mount a fresh one — proof it’s a one-shot hide, not a permanent block.")
        .font(.footnote)
        .foregroundStyle(.secondary)

      Spacer()
    }
    .padding()
    .overlay {
      if showBanner {
        Portal("banner", hostName: PortalRegistry.rootHostName, alignment: .top) {
          Badge(text: "Banner in the root overlay", systemImage: "flag.fill", color: .green)
            .padding(.horizontal)
            .padding(.top, 8)
        }
        .id(bannerInstance)
      }
    }
  }
}

#Preview {
  RemovePortalDemo().portalProvider()
}
