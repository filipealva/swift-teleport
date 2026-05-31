// Demonstrates: hosting a PortalHost inside a presented modal. A modal is a separate
// presentation, so a Portal must target a host that lives *inside* the modal to float above
// it — exactly the pattern documented for react-native-teleport's modal recipe.
import SwiftUI
import Teleport

struct ModalHostDemo: View {
  @State private var showModal = false

  var body: some View {
    VStack(spacing: 20) {
      DemoHeader(
        title: "Modals",
        subtitle: "A modal lives in its own presentation. Put a PortalHost inside it so portal content can float above the modal's own UI."
      )

      Button {
        showModal = true
      } label: {
        Label("Present a modal", systemImage: "rectangle.portrait.and.arrow.right")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.borderedProminent)

      Spacer()
    }
    .padding()
    .fullScreenCover(isPresented: $showModal) {
      ModalContent(dismiss: { showModal = false })
    }
  }
}

private struct ModalContent: View {
  var dismiss: () -> Void
  @State private var showFloating = false

  var body: some View {
    ZStack {
      Color(.systemGroupedBackground).ignoresSafeArea()

      VStack(spacing: 20) {
        Text("Inside the modal").font(.title2.bold())
        Toggle("Float content above this modal", isOn: $showFloating.animation(.snappy))
          .padding(.horizontal)
        Button("Close", action: dismiss)
        Spacer()
      }
      .padding(.top, 60)

      if showFloating {
        Portal("floating", hostName: "modal.overlay", alignment: .top) {
          Badge(text: "Floating above the modal", systemImage: "rectangle.stack.fill", color: .orange)
            .padding()
        }
      }

      // The host lives in the modal's own view hierarchy.
      PortalHost("modal.overlay")
        .ignoresSafeArea()
    }
  }
}

#Preview {
  ModalHostDemo()
}
