// Demonstrates: a stateful view whose live state (running timer + typed text) proves
// that teleporting re-parents the SAME instance instead of recreating it.
import SwiftUI

struct LiveCardView: View {
  var title: String

  @State private var seconds = 0
  @State private var note = ""
  private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(systemName: "bolt.fill")
        Text(title).font(.headline)
        Spacer()
        Text("alive \(seconds)s")
          .font(.subheadline.monospacedDigit())
          .foregroundStyle(.secondary)
      }
      TextField("Type here — survives the teleport", text: $note)
        .textFieldStyle(.roundedBorder)
      Text(note.isEmpty ? "…" : note)
        .font(.footnote)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(.thinMaterial, in: .rect(cornerRadius: 16))
    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.tint.opacity(0.4)))
    .onReceive(timer) { _ in seconds += 1 }
  }
}

#Preview {
  LiveCardView(title: "Live Card").padding()
}
