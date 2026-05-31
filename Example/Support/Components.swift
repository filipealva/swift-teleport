// Demonstrates: shared building blocks used across the demo screens.
import SwiftUI

/// A rounded, colored badge used to make teleported content easy to spot.
struct Badge: View {
  var text: String
  var systemImage: String = "sparkles"
  var color: Color = .accentColor

  var body: some View {
    Label(text, systemImage: systemImage)
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(.white)
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity)
      .background(color.gradient, in: .rect(cornerRadius: 14))
  }
}

/// A dashed outline marking where a host or a portal's local slot lives.
struct SlotOutline: View {
  var label: String
  var color: Color = .secondary

  var body: some View {
    RoundedRectangle(cornerRadius: 14)
      .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
      .foregroundStyle(color.opacity(0.5))
      .overlay {
        Text(label)
          .font(.caption)
          .foregroundStyle(color)
      }
  }
}

/// A standard explanatory header for each demo screen.
struct DemoHeader: View {
  var title: String
  var subtitle: String

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.title2.bold())
      Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
