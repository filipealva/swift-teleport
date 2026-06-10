// Demonstrates: the UIKit PortalView API + animated, shared-element teleports. Tap a card
// to fly it (the same live view) into a full-screen host; tap again to fly it back to its
// slot in the feed. This is the primitive behind Instagram-style transitions.
import UIKit
import Teleport

final class SharedTransitionViewController: UIViewController {
  private let scrollView = UIScrollView()
  private let stack = UIStackView()
  private let dimmingView = UIView()
  private let fullScreenHost = PortalHostView(name: "shared.full")
  private var cards: [PortalView] = []
  private var expandedCard: PortalView?

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemGroupedBackground
    setUpFeed()
    setUpOverlay()
  }

  // Drives the expand/collapse automatically for headless runtime verification
  // (launch with DEMO_AUTODRIVE=shared).
  private var didAutoDrive = false
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard ProcessInfo.processInfo.environment["DEMO_AUTODRIVE"] == "shared", !didAutoDrive else { return }
    didAutoDrive = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
      guard let self, let first = self.cards.first else { return }
      self.expand(first)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
      self?.collapse()
    }
  }

  // MARK: - Feed

  private func setUpFeed() {
    scrollView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(scrollView)

    stack.axis = .vertical
    stack.spacing = 16
    stack.isLayoutMarginsRelativeArrangement = true
    stack.directionalLayoutMargins = .init(top: 16, leading: 16, bottom: 16, trailing: 16)
    stack.translatesAutoresizingMaskIntoConstraints = false
    scrollView.addSubview(stack)

    NSLayoutConstraint.activate([
      scrollView.topAnchor.constraint(equalTo: view.topAnchor),
      scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

      stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
      stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
      stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
      stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
    ])

    for index in 0..<6 {
      let card = makeCard(index: index)
      cards.append(card)

      let slot = UIView()
      slot.translatesAutoresizingMaskIntoConstraints = false
      slot.addSubview(card)
      NSLayoutConstraint.activate([
        card.leadingAnchor.constraint(equalTo: slot.leadingAnchor),
        card.trailingAnchor.constraint(equalTo: slot.trailingAnchor),
        card.topAnchor.constraint(equalTo: slot.topAnchor),
        card.bottomAnchor.constraint(equalTo: slot.bottomAnchor),
        slot.heightAnchor.constraint(equalToConstant: 120),
      ])
      stack.addArrangedSubview(slot)
    }
  }

  private func makeCard(index: Int) -> PortalView {
    let portal = PortalView(name: "shared.card.\(index)")
    portal.translatesAutoresizingMaskIntoConstraints = false

    let content = CardContentView(index: index)
    content.translatesAutoresizingMaskIntoConstraints = false
    portal.contentView.addSubview(content)
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: portal.contentView.leadingAnchor),
      content.trailingAnchor.constraint(equalTo: portal.contentView.trailingAnchor),
      content.topAnchor.constraint(equalTo: portal.contentView.topAnchor),
      content.bottomAnchor.constraint(equalTo: portal.contentView.bottomAnchor),
    ])

    let tap = UITapGestureRecognizer(target: self, action: #selector(cardTapped(_:)))
    content.addGestureRecognizer(tap)
    return portal
  }

  // MARK: - Overlay host

  private func setUpOverlay() {
    dimmingView.backgroundColor = UIColor.black.withAlphaComponent(0)
    dimmingView.isUserInteractionEnabled = false
    dimmingView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(dimmingView)

    fullScreenHost.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(fullScreenHost)

    NSLayoutConstraint.activate([
      dimmingView.topAnchor.constraint(equalTo: view.topAnchor),
      dimmingView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      dimmingView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      dimmingView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

      fullScreenHost.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
      fullScreenHost.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
      fullScreenHost.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
      fullScreenHost.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
    ])

    let tap = UITapGestureRecognizer(target: self, action: #selector(collapse))
    dimmingView.addGestureRecognizer(tap)
  }

  // MARK: - Interaction

  @objc private func cardTapped(_ gesture: UITapGestureRecognizer) {
    guard let content = gesture.view,
          let card = cards.first(where: { $0.contentView.subviews.first === content }) else { return }
    if expandedCard === card {
      collapse()
    } else if expandedCard == nil {
      expand(card)
    }
  }

  private func expand(_ card: PortalView) {
    expandedCard = card
    dimmingView.isUserInteractionEnabled = true
    card.setHostName("shared.full", animated: true)
    UIView.animate(withDuration: 0.35) {
      self.dimmingView.backgroundColor = UIColor.black.withAlphaComponent(0.55)
    }
  }

  @objc private func collapse() {
    guard let card = expandedCard else { return }
    expandedCard = nil
    dimmingView.isUserInteractionEnabled = false
    card.setHostName(nil, animated: true)
    UIView.animate(withDuration: 0.35) {
      self.dimmingView.backgroundColor = UIColor.black.withAlphaComponent(0)
    }
  }
}

// MARK: - Card content

/// A gradient card with a caption. It is the same instance whether shown in the feed slot
/// or expanded full-screen — only its superview changes.
///
/// The gradient is the view's *backing* layer (`layerClass`), not a standalone sublayer: a
/// sublayer sized in `layoutSubviews` runs on its own implicit animation timing and falls out of
/// sync with an animated teleport (visibly square corners / a lagging fill mid-flight), while the
/// backing layer always matches the view's animated bounds exactly.
private final class CardContentView: UIView {
  override class var layerClass: AnyClass { CAGradientLayer.self }
  private var gradient: CAGradientLayer { layer as! CAGradientLayer }
  private let caption = UILabel()

  private static let palettes: [[UIColor]] = [
    [.systemIndigo, .systemPurple],
    [.systemBlue, .systemTeal],
    [.systemPink, .systemOrange],
    [.systemGreen, .systemMint],
    [.systemRed, .systemPink],
    [.systemTeal, .systemBlue],
  ]

  init(index: Int) {
    super.init(frame: .zero)
    layer.cornerRadius = 18
    layer.cornerCurve = .continuous
    clipsToBounds = true

    let palette = Self.palettes[index % Self.palettes.count]
    gradient.colors = palette.map(\.cgColor)
    gradient.startPoint = CGPoint(x: 0, y: 0)
    gradient.endPoint = CGPoint(x: 1, y: 1)

    caption.text = "Card #\(index + 1) — tap to expand"
    caption.textColor = .white
    caption.font = .preferredFont(forTextStyle: .headline)
    caption.translatesAutoresizingMaskIntoConstraints = false
    addSubview(caption)
    NSLayoutConstraint.activate([
      caption.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
      caption.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
