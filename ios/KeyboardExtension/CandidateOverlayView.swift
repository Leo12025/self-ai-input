import UIKit

public protocol CandidateOverlayViewDelegate: AnyObject {
    func candidateOverlay(_ overlay: CandidateOverlayView, didSelect candidate: String)
    func candidateOverlay(_ overlay: CandidateOverlayView, didLongPress candidate: String, from button: UIButton)
    func candidateOverlayDidDismiss(_ overlay: CandidateOverlayView)
}

/// 候选栏左滑或上箭头展开的全候选浮层；点击上屏，长按进入 AI 次级操作。
public final class CandidateOverlayView: UIView, UIGestureRecognizerDelegate {
    public weak var delegate: CandidateOverlayViewDelegate?

    private let titleLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private var buttons: [UIButton] = []
    private var candidates: [String] = []
    private let columns = 4

    public override init(frame: CGRect) {
        super.init(frame: frame)
        buildUI()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        buildUI()
    }

    private func buildUI() {
        backgroundColor = UIColor.systemBackground.withAlphaComponent(0.98)
        layer.cornerRadius = 14
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.22
        layer.shadowRadius = 10
        clipsToBounds = true
        isHidden = true

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .secondaryLabel
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        closeButton.setTitle("收起", for: .normal)
        closeButton.titleLabel?.font = .systemFont(ofSize: 13)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(closeButton)

        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        stackView.axis = .vertical
        stackView.alignment = .fill
        stackView.distribution = .fill
        stackView.spacing = 6
        stackView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stackView)

        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
        swipe.direction = .left
        swipe.cancelsTouchesInView = false
        swipe.delegate = self
        addGestureRecognizer(swipe)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -8),
            titleLabel.heightAnchor.constraint(equalToConstant: 20),

            closeButton.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            closeButton.widthAnchor.constraint(equalToConstant: 44),
            closeButton.heightAnchor.constraint(equalToConstant: 28),

            scrollView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),

            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    /// 在容器中呈现全候选列表。
    public func present(in container: UIView, candidates: [String], source: String) {
        self.candidates = candidates
        titleLabel.text = "全部候选 · \(source)"
        rebuildButtons()

        if superview !== container {
            container.addSubview(self)
            translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 6),
                trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -6),
                topAnchor.constraint(equalTo: container.topAnchor, constant: 30),
                bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -6)
            ])
        }
        isHidden = false
        alpha = 0
        scrollView.contentOffset = .zero
        UIView.animate(withDuration: 0.15) { self.alpha = 1 }
    }

    public func dismiss() {
        guard superview != nil else { return }
        isHidden = true
        removeFromSuperview()
    }

    private func rebuildButtons() {
        buttons.forEach { $0.removeFromSuperview() }
        buttons.removeAll()
        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for start in stride(from: 0, to: candidates.count, by: columns) {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = 6
            for index in start..<min(start + columns, candidates.count) {
                let button = UIButton(type: .system)
                button.setTitle(candidates[index], for: .normal)
                button.titleLabel?.font = .systemFont(ofSize: 15, weight: index == start ? .semibold : .regular)
                button.tag = index
                button.heightAnchor.constraint(equalToConstant: 40).isActive = true
                button.addTarget(self, action: #selector(candidateTapped(_:)), for: .touchUpInside)

                let longPress = UILongPressGestureRecognizer(target: self, action: #selector(candidateLongPressed(_:)))
                longPress.minimumPressDuration = 0.5
                longPress.cancelsTouchesInView = false
                longPress.delegate = self
                button.addGestureRecognizer(longPress)

                row.addArrangedSubview(button)
                buttons.append(button)
            }
            stackView.addArrangedSubview(row)
        }
    }

    @objc private func closeTapped() {
        delegate?.candidateOverlayDidDismiss(self)
        dismiss()
    }

    @objc private func candidateTapped(_ button: UIButton) {
        guard candidates.indices.contains(button.tag) else { return }
        delegate?.candidateOverlay(self, didSelect: candidates[button.tag])
    }

    @objc private func candidateLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began,
              let button = recognizer.view as? UIButton,
              candidates.indices.contains(button.tag) else { return }
        delegate?.candidateOverlay(self, didLongPress: candidates[button.tag], from: button)
    }

    @objc private func handleSwipe(_ recognizer: UISwipeGestureRecognizer) {
        guard recognizer.direction == .left else { return }
        delegate?.candidateOverlayDidDismiss(self)
        dismiss()
    }
}
