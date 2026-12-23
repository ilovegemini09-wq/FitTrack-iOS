import SwiftUI
import UIKit

public enum SetRowField: Hashable, Sendable {
    case weight
    case reps
    case distance
    case duration
    case incline
    case speed
    case calories
}

public enum FastNumericMode: Equatable, Sendable {
    case decimal(maxFractionDigits: Int)
    case integer
    case durationMMSS
}

public struct KeyboardChipAction: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case nudge(Double)
        case durationDoubleZero
        case durationDeltaSeconds(Int)
    }

    public let id: String
    public let title: String
    public let kind: Kind

    public init(id: String, title: String, kind: Kind) {
        self.id = id
        self.title = title
        self.kind = kind
    }
}

public struct KeyboardBarConfig: Equatable, Sendable {
    public let chips: [KeyboardChipAction]
    public let showNextButton: Bool
    public let showLogButton: Bool

    public init(
        chips: [KeyboardChipAction],
        showNextButton: Bool,
        showLogButton: Bool
    ) {
        self.chips = chips
        self.showNextButton = showNextButton
        self.showLogButton = showLogButton
    }
}

@MainActor
private final class WeakTextFieldRef {
    weak var field: UITextField?
    init(_ field: UITextField) {
        self.field = field
    }
}

@MainActor
public final class SetRowResponderRegistry {
    private var fields: [SetRowField: WeakTextFieldRef] = [:]

    public init() {}

    public func register(_ field: UITextField, for key: SetRowField) {
        fields[key] = WeakTextFieldRef(field)
    }

    public func focus(_ key: SetRowField) {
        guard let target = fields[key]?.field else { return }
        target.becomeFirstResponder()
    }

    public func resignAll() {
        for ref in fields.values {
            if let f = ref.field, f.isFirstResponder {
                f.resignFirstResponder()
                return
            }
        }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

@MainActor
final class WorkoutKeyboardAccessoryView: UIInputView {
    private static let barHeight: CGFloat = 50

    private let scrollView = UIScrollView()
    private let chipsStack = UIStackView()
    private let rightStack = UIStackView()
    private var backdropView: UIVisualEffectView?

    private var lastConfig: KeyboardBarConfig?
    private var onChip: ((KeyboardChipAction) -> Void)?
    private var onNext: (() -> Void)?
    private var onLogOrDone: (() -> Void)?

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 0, height: Self.barHeight), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        autoresizingMask = [.flexibleWidth]
        setupLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.barHeight)
    }

    private func setupLayout() {
        if #available(iOS 26.0, *) {
            backgroundColor = .clear
        } else {
            let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
            blur.translatesAutoresizingMaskIntoConstraints = false
            addSubview(blur)
            NSLayoutConstraint.activate([
                blur.topAnchor.constraint(equalTo: topAnchor),
                blur.bottomAnchor.constraint(equalTo: bottomAnchor),
                blur.leadingAnchor.constraint(equalTo: leadingAnchor),
                blur.trailingAnchor.constraint(equalTo: trailingAnchor),
            ])
            backdropView = blur
        }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = false

        chipsStack.translatesAutoresizingMaskIntoConstraints = false
        chipsStack.axis = .horizontal
        chipsStack.spacing = 6
        chipsStack.alignment = .center

        rightStack.translatesAutoresizingMaskIntoConstraints = false
        rightStack.axis = .horizontal
        rightStack.spacing = 6
        rightStack.alignment = .center
        rightStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        rightStack.setContentHuggingPriority(.required, for: .horizontal)

        scrollView.addSubview(chipsStack)
        addSubview(scrollView)
        addSubview(rightStack)

        let guide = safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 10),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.trailingAnchor.constraint(lessThanOrEqualTo: rightStack.leadingAnchor, constant: -8),

            chipsStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            chipsStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            chipsStack.centerYAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerYAnchor),
            chipsStack.heightAnchor.constraint(equalToConstant: 34),

            rightStack.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -10),
            rightStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            rightStack.heightAnchor.constraint(equalToConstant: 34),
        ])
    }

    func configure(
        config: KeyboardBarConfig,
        onChip: @escaping (KeyboardChipAction) -> Void,
        onNext: (() -> Void)?,
        onLogOrDone: @escaping () -> Void
    ) {
        self.onChip = onChip
        self.onNext = onNext
        self.onLogOrDone = onLogOrDone

        guard lastConfig != config else { return }
        lastConfig = config

        chipsStack.arrangedSubviews.forEach {
            chipsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        rightStack.arrangedSubviews.forEach {
            rightStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        for chip in config.chips {
            let btn = makeChipButton(chip)
            chipsStack.addArrangedSubview(btn)
        }

        if config.showNextButton {
            rightStack.addArrangedSubview(makeNextButton())
        }

        rightStack.addArrangedSubview(makePrimaryButton(isLog: config.showLogButton))
    }

    private func makeChipButton(_ chip: KeyboardChipAction) -> UIButton {
        var cfg: UIButton.Configuration
        if #available(iOS 26.0, *) {
            cfg = .glass()
            cfg.baseForegroundColor = .label
        } else {
            cfg = .gray()
            cfg.baseForegroundColor = .label
        }
        cfg.cornerStyle = .capsule
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 11, bottom: 6, trailing: 11)
        let chipBase = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .footnote).pointSize
        let chipFont = UIFont.monospacedDigitSystemFont(ofSize: min(15, max(12, chipBase)), weight: .semibold)
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = chipFont
            return outgoing
        }
        cfg.title = chip.title

        let action = UIAction { [weak self] _ in
            UISelectionFeedbackGenerator().selectionChanged()
            self?.onChip?(chip)
        }
        let button = UIButton(configuration: cfg, primaryAction: action)
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        return button
    }

    private func makeNextButton() -> UIButton {
        var cfg: UIButton.Configuration
        if #available(iOS 26.0, *) {
            cfg = .glass()
            cfg.baseForegroundColor = .label
        } else {
            cfg = .gray()
            cfg.baseForegroundColor = .label
        }
        cfg.cornerStyle = .capsule
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
        cfg.image = UIImage(systemName: "arrow.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold))
        cfg.imagePlacement = .trailing
        cfg.imagePadding = 4
        let nextBase = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .footnote).pointSize
        let nextFont = UIFont.systemFont(ofSize: min(15, max(12, nextBase)), weight: .semibold)
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = nextFont
            return outgoing
        }
        cfg.title = L10n.string("Next")

        let action = UIAction { [weak self] _ in
            UISelectionFeedbackGenerator().selectionChanged()
            self?.onNext?()
        }
        let button = UIButton(configuration: cfg, primaryAction: action)
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        return button
    }

    private func makePrimaryButton(isLog: Bool) -> UIButton {
        var cfg: UIButton.Configuration
        let tintColor = isLog ? UIColor(AppTheme.tealCyan) : UIColor(AppTheme.electricBlue)
        if #available(iOS 26.0, *) {
            cfg = .prominentGlass()
            cfg.baseBackgroundColor = tintColor
            cfg.baseForegroundColor = .white
        } else {
            cfg = .filled()
            cfg.baseBackgroundColor = tintColor
            cfg.baseForegroundColor = .white
        }
        cfg.cornerStyle = .capsule
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
        if isLog {
            cfg.image = UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
            cfg.imagePlacement = .leading
            cfg.imagePadding = 4
        }
        let primaryBase = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .footnote).pointSize
        let primaryFont = UIFont.systemFont(ofSize: min(15, max(12, primaryBase)), weight: .bold)
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = primaryFont
            return outgoing
        }
        cfg.title = isLog ? L10n.string("Log") : L10n.string("Done")

        let action = UIAction { [weak self] _ in
            if !isLog {
                UISelectionFeedbackGenerator().selectionChanged()
            }
            self?.onLogOrDone?()
        }
        let button = UIButton(configuration: cfg, primaryAction: action)
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        return button
    }
}

public final class FitTrackNumericTextField: UITextField {
    var pinCaretToEnd = false
    let accessoryBar = WorkoutKeyboardAccessoryView()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        inputAccessoryView = accessoryBar
        borderStyle = .none
        backgroundColor = .clear
        autocorrectionType = .no
        spellCheckingType = .no
        smartInsertDeleteType = .no
        smartQuotesType = .no
        smartDashesType = .no
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func closestPosition(to point: CGPoint) -> UITextPosition? {
        if pinCaretToEnd {
            return endOfDocument
        }
        return super.closestPosition(to: point)
    }

    public override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if pinCaretToEnd && (
            action == #selector(UIResponderStandardEditActions.cut(_:))
                || action == #selector(UIResponderStandardEditActions.paste(_:))
                || action == #selector(UIResponderStandardEditActions.select(_:))
                || action == #selector(UIResponderStandardEditActions.selectAll(_:))
        ) {
            return false
        }
        return super.canPerformAction(action, withSender: sender)
    }

    func moveCaretToEnd() {
        let end = endOfDocument
        selectedTextRange = textRange(from: end, to: end)
    }

    func selectAllText() {
        selectedTextRange = textRange(from: beginningOfDocument, to: endOfDocument)
    }
}

@MainActor
public struct FastNumericField: UIViewRepresentable {
    public let field: SetRowField
    @Binding public var text: String
    public var durationSeconds: Int?
    public var onDurationSecondsChange: ((Int) -> Void)?
    public var placeholder: String
    public var mode: FastNumericMode
    public var textAlignment: NSTextAlignment
    public var textStyle: UIFont.TextStyle
    public var weight: UIFont.Weight
    public var restoreIfEmpty: Bool
    public var isSuggestedValue: Bool
    public var keyboardConfig: KeyboardBarConfig
    public var registry: SetRowResponderRegistry
    public var onFocusChange: (Bool) -> Void
    public var onChipAction: (KeyboardChipAction) -> Void
    public var onNext: (() -> Void)?
    public var onLogOrDone: () -> Void

    public init(
        field: SetRowField,
        text: Binding<String>,
        durationSeconds: Int? = nil,
        onDurationSecondsChange: ((Int) -> Void)? = nil,
        placeholder: String = "0",
        mode: FastNumericMode,
        textAlignment: NSTextAlignment = .center,
        textStyle: UIFont.TextStyle = .callout,
        weight: UIFont.Weight = .semibold,
        restoreIfEmpty: Bool = true,
        isSuggestedValue: Bool = false,
        keyboardConfig: KeyboardBarConfig,
        registry: SetRowResponderRegistry,
        onFocusChange: @escaping (Bool) -> Void,
        onChipAction: @escaping (KeyboardChipAction) -> Void,
        onNext: (() -> Void)? = nil,
        onLogOrDone: @escaping () -> Void
    ) {
        self.field = field
        self._text = text
        self.durationSeconds = durationSeconds
        self.onDurationSecondsChange = onDurationSecondsChange
        self.placeholder = placeholder
        self.mode = mode
        self.textAlignment = textAlignment
        self.textStyle = textStyle
        self.weight = weight
        self.restoreIfEmpty = restoreIfEmpty
        self.isSuggestedValue = isSuggestedValue
        self.keyboardConfig = keyboardConfig
        self.registry = registry
        self.onFocusChange = onFocusChange
        self.onChipAction = onChipAction
        self.onNext = onNext
        self.onLogOrDone = onLogOrDone
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeUIView(context: Context) -> FitTrackNumericTextField {
        let textField = FitTrackNumericTextField(frame: .zero)
        textField.delegate = context.coordinator
        textField.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        textField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        applyConfiguration(to: textField, coordinator: context.coordinator, initial: true)
        return textField
    }

    public func updateUIView(_ textField: FitTrackNumericTextField, context: Context) {
        context.coordinator.parent = self
        applyConfiguration(to: textField, coordinator: context.coordinator, initial: false)
    }

    private func applyConfiguration(to textField: FitTrackNumericTextField, coordinator: Coordinator, initial: Bool) {
        registry.register(textField, for: field)

        let font = Self.scaledMonospacedFont(textStyle: textStyle, weight: weight)
        textField.font = font
        textField.adjustsFontForContentSizeCategory = true
        textField.textColor = (isSuggestedValue && !textField.isFirstResponder) ? .secondaryLabel : .label
        textField.tintColor = UIColor(AppTheme.electricBlue)
        textField.textAlignment = textAlignment
        textField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: UIColor.secondaryLabel,
                .font: font,
            ]
        )

        switch mode {
        case .decimal:
            textField.keyboardType = .decimalPad
            textField.pinCaretToEnd = false
        case .integer:
            textField.keyboardType = .numberPad
            textField.pinCaretToEnd = false
        case .durationMMSS:
            textField.keyboardType = .numberPad
            textField.pinCaretToEnd = true
        }

        textField.accessoryBar.configure(
            config: keyboardConfig,
            onChip: { [weak coordinator, weak textField] chip in
                guard let coordinator, let textField else { return }
                coordinator.handleChip(chip, on: textField)
            },
            onNext: { [weak coordinator] in
                coordinator?.parent.onNext?()
            },
            onLogOrDone: { [weak coordinator] in
                coordinator?.parent.onLogOrDone()
            }
        )

        if initial || (!coordinator.isUpdatingFromUIKit && !textField.isFirstResponder) {
            if textField.text != text {
                textField.text = text
            }
            if mode == .durationMMSS {
                coordinator.durationDigits = DurationInputFormatter.digits(fromSeconds: durationSeconds ?? 0)
            }
        }
    }

    private static func scaledMonospacedFont(textStyle: UIFont.TextStyle, weight: UIFont.Weight) -> UIFont {
        let basePointSize = UIFontDescriptor.preferredFontDescriptor(
            withTextStyle: textStyle,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)
        ).pointSize
        let mono = UIFont.monospacedDigitSystemFont(ofSize: basePointSize, weight: weight)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: mono)
    }

    @MainActor
    public final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: FastNumericField
        var awaitingFirstKeystroke = false
        var preEditText = ""
        var preEditDurationSec = 0
        var durationDigits = ""
        var isUpdatingFromUIKit = false

        init(_ parent: FastNumericField) {
            self.parent = parent
        }

        func handleChip(_ chip: KeyboardChipAction, on textField: FitTrackNumericTextField) {
            awaitingFirstKeystroke = false

            switch chip.kind {
            case .durationDoubleZero:
                guard parent.mode == .durationMMSS else { return }
                durationDigits = DurationInputFormatter.appendDoubleZero(to: durationDigits)
                let formatted = DurationInputFormatter.formatDisplay(digits: durationDigits)
                let sec = DurationInputFormatter.seconds(fromDigits: durationDigits)
                applyDurationUpdate(formatted: formatted, seconds: sec, on: textField)

            case .durationDeltaSeconds(let delta):
                guard parent.mode == .durationMMSS else { return }
                let currentSec = DurationInputFormatter.seconds(fromDigits: durationDigits)
                let nextSec = DurationInputFormatter.adjustSeconds(currentSec, deltaSeconds: delta)
                durationDigits = DurationInputFormatter.digits(fromSeconds: nextSec)
                let formatted = DurationInputFormatter.formatAdaptive(nextSec)
                applyDurationUpdate(formatted: formatted, seconds: nextSec, on: textField)

            case .nudge:
                parent.onChipAction(chip)
                isUpdatingFromUIKit = true
                let updated = parent.text
                if textField.text != updated {
                    textField.text = updated
                    textField.moveCaretToEnd()
                }
                isUpdatingFromUIKit = false
            }
        }

        private func applyDurationUpdate(formatted: String, seconds: Int, on textField: FitTrackNumericTextField) {
            isUpdatingFromUIKit = true
            textField.text = formatted
            textField.moveCaretToEnd()
            parent.text = formatted
            parent.onDurationSecondsChange?(seconds)
            isUpdatingFromUIKit = false
        }

        @objc func editingChanged(_ textField: UITextField) {
            guard !isUpdatingFromUIKit, parent.mode != .durationMMSS else { return }
            let current = textField.text ?? ""
            if parent.text != current {
                parent.text = current
            }
        }

        public func textFieldDidBeginEditing(_ textField: UITextField) {
            awaitingFirstKeystroke = true
            preEditText = textField.text ?? ""
            textField.textColor = .label
            if parent.mode == .durationMMSS {
                let sec = parent.durationSeconds ?? 0
                preEditDurationSec = sec
                durationDigits = DurationInputFormatter.digits(fromSeconds: sec)
            }
            if let numericField = textField as? FitTrackNumericTextField {
                numericField.selectAllText()
                DispatchQueue.main.async { [weak self, weak numericField] in
                    guard let self, let numericField, numericField.isFirstResponder, self.awaitingFirstKeystroke else { return }
                    numericField.selectAllText()
                }
            }
            UISelectionFeedbackGenerator().selectionChanged()
            parent.onFocusChange(true)
        }

        public func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            guard let numericField = textField as? FitTrackNumericTextField else {
                return true
            }

            switch parent.mode {
            case .durationMMSS:
                if string.isEmpty {
                    if awaitingFirstKeystroke {
                        durationDigits = ""
                        awaitingFirstKeystroke = false
                    } else {
                        durationDigits = DurationInputFormatter.backspace(from: durationDigits)
                    }
                } else {
                    let digitsOnly = string.filter { $0.isASCII && $0.isNumber }
                    guard !digitsOnly.isEmpty else { return false }
                    if awaitingFirstKeystroke {
                        durationDigits = ""
                        awaitingFirstKeystroke = false
                    }
                    for ch in digitsOnly {
                        durationDigits = DurationInputFormatter.appendDigit(ch, to: durationDigits)
                    }
                }
                let formatted = DurationInputFormatter.formatDisplay(digits: durationDigits)
                let sec = DurationInputFormatter.seconds(fromDigits: durationDigits)
                applyDurationUpdate(formatted: formatted, seconds: sec, on: numericField)
                return false

            case .integer:
                if string.isEmpty {
                    awaitingFirstKeystroke = false
                    return true
                }
                let digitsOnly = string.filter { $0.isASCII && $0.isNumber }
                guard !digitsOnly.isEmpty else { return false }

                if awaitingFirstKeystroke {
                    awaitingFirstKeystroke = false
                    let next = String(digitsOnly.prefix(6))
                    isUpdatingFromUIKit = true
                    numericField.text = next
                    numericField.moveCaretToEnd()
                    parent.text = next
                    isUpdatingFromUIKit = false
                    return false
                }

                let existing = numericField.text ?? ""
                guard let swiftRange = Range(range, in: existing) else { return false }
                let candidate = existing.replacingCharacters(in: swiftRange, with: digitsOnly)
                guard candidate.count <= 6 else { return false }
                if digitsOnly != string {
                    isUpdatingFromUIKit = true
                    numericField.text = candidate
                    numericField.moveCaretToEnd()
                    parent.text = candidate
                    isUpdatingFromUIKit = false
                    return false
                }
                return true

            case .decimal(let maxFractionDigits):
                if string.isEmpty {
                    awaitingFirstKeystroke = false
                    return true
                }
                let normalized = string.replacingOccurrences(of: ",", with: ".")
                let validChars = normalized.filter { ($0.isASCII && $0.isNumber) || $0 == "." }
                guard !validChars.isEmpty else { return false }

                if awaitingFirstKeystroke {
                    awaitingFirstKeystroke = false
                    var next = validChars == "." ? "0." : validChars
                    if next.hasPrefix(".") {
                        next = "0" + next
                    }
                    next = Self.sanitizedDecimal(next, maxFractionDigits: maxFractionDigits)
                    guard next.count <= 7 else { return false }
                    isUpdatingFromUIKit = true
                    numericField.text = next
                    numericField.moveCaretToEnd()
                    parent.text = next
                    isUpdatingFromUIKit = false
                    return false
                }

                let existing = numericField.text ?? ""
                guard let swiftRange = Range(range, in: existing) else { return false }
                let candidate = existing.replacingCharacters(in: swiftRange, with: validChars)
                guard Self.isValidDecimalCandidate(candidate, maxFractionDigits: maxFractionDigits) else {
                    return false
                }
                if validChars != string {
                    isUpdatingFromUIKit = true
                    numericField.text = candidate
                    numericField.moveCaretToEnd()
                    parent.text = candidate
                    isUpdatingFromUIKit = false
                    return false
                }
                return true
            }
        }

        public func textFieldDidEndEditing(_ textField: UITextField) {
            isUpdatingFromUIKit = true
            switch parent.mode {
            case .durationMMSS:
                let finalSec: Int
                if awaitingFirstKeystroke {
                    finalSec = preEditDurationSec
                } else {
                    finalSec = DurationInputFormatter.seconds(fromDigits: durationDigits)
                }
                durationDigits = DurationInputFormatter.digits(fromSeconds: finalSec)
                let normalized = DurationInputFormatter.formatAdaptive(finalSec)
                textField.text = normalized
                parent.text = normalized
                parent.onDurationSecondsChange?(finalSec)

            case .decimal, .integer:
                let trimmed = (textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if parent.restoreIfEmpty && trimmed.isEmpty && awaitingFirstKeystroke {
                    textField.text = preEditText
                    parent.text = preEditText
                }
            }
            isUpdatingFromUIKit = false
            awaitingFirstKeystroke = false
            textField.textColor = parent.isSuggestedValue ? .secondaryLabel : .label
            parent.onFocusChange(false)
        }

        private static func sanitizedDecimal(_ raw: String, maxFractionDigits: Int) -> String {
            var seenDot = false
            var fractionCount = 0
            var result = ""
            for ch in raw {
                if ch == "." {
                    guard !seenDot else { continue }
                    seenDot = true
                    result.append(ch)
                } else if ch.isASCII && ch.isNumber {
                    if seenDot {
                        guard fractionCount < maxFractionDigits else { continue }
                        fractionCount += 1
                    }
                    result.append(ch)
                }
            }
            return result
        }

        private static func isValidDecimalCandidate(_ candidate: String, maxFractionDigits: Int) -> Bool {
            guard candidate.count <= 7 else { return false }
            let parts = candidate.split(separator: ".", omittingEmptySubsequences: false)
            if parts.count > 2 { return false }
            if parts.count == 2 && parts[1].count > maxFractionDigits { return false }
            return true
        }
    }
}
