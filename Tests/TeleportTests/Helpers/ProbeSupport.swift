#if canImport(UIKit)
import SwiftUI
import UIKit
import Teleport

/// Counts how many times SwiftUI builds the portal content. If a teleport recreates the
/// content (instead of re-parenting the same instance), this increments — i.e. state is lost.
final class MakeCounter: @unchecked Sendable {
  var makes = 0
}

/// A representable whose `makeUIView` bumps a counter, so a test can detect content rebuilds.
struct CountingRepresentable: UIViewRepresentable {
  let counter: MakeCounter
  func makeUIView(context: Context) -> UIView {
    counter.makes += 1
    let view = UIView()
    view.backgroundColor = .clear
    return view
  }
  func updateUIView(_ uiView: UIView, context: Context) {}
}

@MainActor
@Observable
final class TeleportProbeModel {
  var inHost = false
}

/// A ZStack that teleports `CountingRepresentable` in and out of a host as `model.inHost` flips.
struct TeleportProbe: View {
  let model: TeleportProbeModel
  let counter: MakeCounter

  var body: some View {
    ZStack {
      Portal(hostName: model.inHost ? "probe.host" : nil) {
        CountingRepresentable(counter: counter).frame(width: 30, height: 30)
      }
      PortalHost("probe.host")
    }
  }
}
#endif
