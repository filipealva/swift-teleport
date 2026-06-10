// Demonstrates: a heavy native view (WKWebView) whose internal state is preserved across
// teleports. The page runs a JS clock from the moment it loads, so when it teleports into
// a host you can see it was already initialized (the clock is ahead of zero).
import SwiftUI
import WebKit

struct PreloadWebView: UIViewRepresentable {
  func makeUIView(context: Context) -> WKWebView {
    let webView = WKWebView()
    webView.isOpaque = false
    webView.backgroundColor = .clear
    // Round on the layer, not via SwiftUI clipShape — a clipped offscreen web view is treated
    // as non-viewable by WebKit, which then defers loading the page and defeats the preload.
    webView.clipsToBounds = true
    webView.layer.cornerRadius = 16
    webView.layer.cornerCurve = .continuous
    webView.loadHTMLString(Self.html, baseURL: nil)
    return webView
  }

  func updateUIView(_ uiView: WKWebView, context: Context) {}

  // A self-contained page (no network) with a JS clock proving when it loaded.
  private static let html = """
  <!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
  <style>
    body { font-family: -apple-system, system-ui; margin: 0; height: 100vh;
           display: flex; flex-direction: column; align-items: center; justify-content: center;
           background: linear-gradient(160deg, #5e5ce6, #bf5af2); color: white; }
    .big { font-size: 64px; font-variant-numeric: tabular-nums; font-weight: 700; }
    .label { opacity: .85; margin-top: 8px; }
    input { margin-top: 18px; padding: 10px 14px; border-radius: 10px; border: none; font-size: 16px; }
  </style></head>
  <body>
    <div class="big" id="clock">0.0s</div>
    <div class="label">running since this WKWebView was created</div>
    <input id="field" placeholder="Type — preserved across teleports" />
    <script>
      const start = Date.now();
      setInterval(() => {
        document.getElementById('clock').textContent =
          ((Date.now() - start) / 1000).toFixed(1) + 's';
      }, 100);
    </script>
  </body></html>
  """
}
