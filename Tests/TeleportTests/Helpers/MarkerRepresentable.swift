#if canImport(UIKit)
import SwiftUI
import UIKit

/// Wraps a known `UIView` so a test can follow it through the SwiftUI `Portal` bridge and
/// assert where it ends up in the view hierarchy.
struct MarkerRepresentable: UIViewRepresentable {
  let view: UIView
  func makeUIView(context: Context) -> UIView { view }
  func updateUIView(_ uiView: UIView, context: Context) {}
}
#endif
