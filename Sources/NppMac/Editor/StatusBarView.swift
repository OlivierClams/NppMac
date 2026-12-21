import AppKit

final class StatusBarView: NSView {

    private let leftLabel = NSTextField(labelWithString: "")
    private let centerLabel = NSTextField(labelWithString: "")
    private let controlsStack = NSStackView()

    private(set) var asciiRadio: NSButton!
    private(set) var hexRadio: NSButton!
    private(set) var encodingPopup = NSPopUpButton()
    private(set) var fontPopup = NSPopUpButton()
    private(set) var fontSizePopup = NSPopUpButton()
    private(set) var defaultLineEndingPopup = NSPopUpButton()
    private(set) var formatButton: NSButton!

    var onViewModeChange: ((Bool) -> Void)?
    var onEncodingChange: ((String) -> Void)?
    var onFontFamilyChange: ((Int, String) -> Void)?
    var onFontSizeChange: ((CGFloat) -> Void)?
    var onDefaultLineEndingChange: ((LineEnding) -> Void)?
    var onFormatSourceCode: (() -> Void)?

    var controlsStackForTesting: NSStackView { controlsStack }

    private let fontFamilies = Prefs.monospacedFamilies()
    private let localization = LocalizationBag()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        for label in [leftLabel, centerLabel] {
            label.font = font
            label.textColor = .secondaryLabelColor
            label.lineBreakMode = .byTruncatingTail
            label.maximumNumberOfLines = 1
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
        }
        leftLabel.alignment = .left
        centerLabel.alignment = .center
        leftLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        leftLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        centerLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        // Let the centered length/lines label shift left before it gets truncated;
        // it only compresses if the window is too narrow for all status items.
        centerLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        setupControls()
        addSubview(controlsStack)

        let centered = centerLabel.centerXAnchor.constraint(equalTo: centerXAnchor)
        centered.priority = NSLayoutConstraint.Priority(500)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
            centered,
            centerLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            centerLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 260),
            leftLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            leftLabel.trailingAnchor.constraint(lessThanOrEqualTo: centerLabel.leadingAnchor, constant: -10),
            leftLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            centerLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leftLabel.trailingAnchor, constant: 10),
            centerLabel.trailingAnchor.constraint(lessThanOrEqualTo: controlsStack.leadingAnchor, constant: -10),
            controlsStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            controlsStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            controlsStack.leadingAnchor.constraint(greaterThanOrEqualTo: centerLabel.trailingAnchor, constant: 10)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Controls

    private func makePopup(width: CGFloat, toolTip: String,
                           accessibilityLabel: String) -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.translatesAutoresizingMaskIntoConstraints = false
        popup.controlSize = .small
        popup.font = .systemFont(ofSize: 11)
        popup.bezelStyle = .rounded
        popup.toolTip = toolTip
        popup.setAccessibilityLabel(accessibilityLabel)
        popup.widthAnchor.constraint(equalToConstant: width).isActive = true
        return popup
    }

    private func makeRadio(title: String, tag: Int, toolTip: String,
                           accessibilityLabel: String) -> NSButton {
        let button = NSButton(radioButtonWithTitle: title, target: self,
                              action: #selector(viewModeChanged(_:)))
        button.tag = tag
        button.translatesAutoresizingMaskIntoConstraints = false
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11)
        button.toolTip = toolTip
        button.setAccessibilityLabel(accessibilityLabel)
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }

    private func makeSeparator() -> NSBox {
        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            separator.widthAnchor.constraint(equalToConstant: 1),
            separator.heightAnchor.constraint(equalToConstant: 14)
        ])
        return separator
    }

    private func setupControls() {
        formatButton = NSButton(title: L10n.t("Format Source Code"), target: self,
                                action: #selector(formatSourceCodeClicked(_:)))
        formatButton.translatesAutoresizingMaskIntoConstraints = false
        formatButton.controlSize = .small
        formatButton.font = .systemFont(ofSize: 11)
        formatButton.bezelStyle = .rounded
        formatButton.toolTip = L10n.t("Format the selection or the whole document (⌃⇧F)")
        formatButton.setAccessibilityLabel(L10n.t("Format Source Code"))
        formatButton.setContentHuggingPriority(.required, for: .horizontal)
        formatButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        localization.add { [weak self] in
            guard let self else { return }
            self.formatButton.title = L10n.t("Format Source Code")
            self.formatButton.toolTip = L10n.t("Format the selection or the whole document (⌃⇧F)")
            self.formatButton.setAccessibilityLabel(L10n.t("Format Source Code"))
        }

        asciiRadio = makeRadio(title: L10n.t("ASCII"), tag: 0,
                               toolTip: L10n.t("Show the document as text (ASCII view)"),
                               accessibilityLabel: L10n.t("ASCII view"))
        hexRadio = makeRadio(title: L10n.t("Hex"), tag: 1,
                             toolTip: L10n.t("Show the document as hexadecimal bytes (Hex view)"),
                             accessibilityLabel: L10n.t("Hex view"))

        localization.add { [weak self] in
            guard let self else { return }
            self.asciiRadio.title = L10n.t("ASCII")
            self.asciiRadio.toolTip = L10n.t("Show the document as text (ASCII view)")
            self.asciiRadio.setAccessibilityLabel(L10n.t("ASCII view"))
            self.hexRadio.title = L10n.t("Hex")
            self.hexRadio.toolTip = L10n.t("Show the document as hexadecimal bytes (Hex view)")
            self.hexRadio.setAccessibilityLabel(L10n.t("Hex view"))
        }

        let separator = makeSeparator()

        encodingPopup = makePopup(width: 118, toolTip: L10n.t("Encoding of the current document"),
                                  accessibilityLabel: L10n.t("Document encoding"))
        encodingPopup.target = self
        encodingPopup.action = #selector(encodingChanged(_:))
        for encoding in TextEncoding.all {
            encodingPopup.addItem(withTitle: encoding.name)
            encodingPopup.lastItem?.representedObject = encoding.name
        }
        localization.add { [weak self] in
            self?.encodingPopup.setAccessibilityLabel(L10n.t("Document encoding"))
        }

        fontPopup = makePopup(width: 124, toolTip: L10n.t("Editor font family"),
                              accessibilityLabel: L10n.t("Editor font family"))
        fontPopup.target = self
        fontPopup.action = #selector(fontFamilyChanged(_:))
        // Keep the default option short enough to fit in the status bar.
        fontPopup.addItems(withTitles: fontFamilies.enumerated().map {
            $0.offset == 0 ? L10n.t("System Mono") : $0.element
        })
        localization.add { [weak self] in
            self?.fontPopup.item(at: 0)?.title = L10n.t("System Mono")
            self?.fontPopup.setAccessibilityLabel(L10n.t("Editor font family"))
        }

        fontSizePopup = makePopup(width: 52, toolTip: L10n.t("Editor font size"),
                                  accessibilityLabel: L10n.t("Editor font size"))
        fontSizePopup.target = self
        fontSizePopup.action = #selector(fontSizeChanged(_:))
        for size in 7...72 {
            fontSizePopup.addItem(withTitle: "\(size) pt")
            fontSizePopup.lastItem?.tag = size
        }
        localization.add { [weak self] in
            self?.fontSizePopup.setAccessibilityLabel(L10n.t("Editor font size"))
        }

        defaultLineEndingPopup = makePopup(width: 122,
                                           toolTip: L10n.t("Default line ending for new documents"),
                                           accessibilityLabel: L10n.t("Default line ending"))
        defaultLineEndingPopup.target = self
        defaultLineEndingPopup.action = #selector(defaultLineEndingChanged(_:))
        for ending in LineEnding.allCases {
            defaultLineEndingPopup.addItem(withTitle: L10n.f("Default EOL: %@", ending.displayName))
            defaultLineEndingPopup.lastItem?.representedObject = ending.rawValue
        }
        localization.add { [weak self] in
            guard let self else { return }
            for (index, ending) in LineEnding.allCases.enumerated() {
                self.defaultLineEndingPopup.item(at: index)?.title = L10n.f("Default EOL: %@", ending.displayName)
            }
            self.defaultLineEndingPopup.setAccessibilityLabel(L10n.t("Default line ending"))
        }

        controlsStack.orientation = .horizontal
        controlsStack.alignment = .centerY
        controlsStack.spacing = 5
        controlsStack.translatesAutoresizingMaskIntoConstraints = false
        controlsStack.setContentHuggingPriority(.required, for: .horizontal)
        controlsStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        controlsStack.setAccessibilityLabel(L10n.t("Status bar settings"))
        localization.add { [weak self] in
            self?.controlsStack.setAccessibilityLabel(L10n.t("Status bar settings"))
        }
        for view in [formatButton!, makeSeparator(), asciiRadio!, hexRadio!, separator,
                     encodingPopup, fontPopup, fontSizePopup, defaultLineEndingPopup] {
            controlsStack.addArrangedSubview(view)
        }
        for popup in [encodingPopup, fontPopup, fontSizePopup, defaultLineEndingPopup] {
            popup.setContentHuggingPriority(.required, for: .horizontal)
            popup.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
    }

    // MARK: - Actions

    @objc func formatSourceCodeClicked(_ sender: NSButton) {
        onFormatSourceCode?()
    }

    @objc func viewModeChanged(_ sender: NSButton) {
        let isHex = sender.tag == 1
        asciiRadio.state = isHex ? .off : .on
        hexRadio.state = isHex ? .on : .off
        onViewModeChange?(isHex)
    }

    @objc func encodingChanged(_ sender: NSPopUpButton) {
        guard let name = sender.selectedItem?.representedObject as? String else { return }
        onEncodingChange?(name)
    }

    @objc func fontFamilyChanged(_ sender: NSPopUpButton) {
        onFontFamilyChange?(sender.indexOfSelectedItem, sender.titleOfSelectedItem ?? "")
    }

    @objc func fontSizeChanged(_ sender: NSPopUpButton) {
        guard let size = sender.selectedItem?.tag, size > 0 else { return }
        onFontSizeChange?(CGFloat(size))
    }

    @objc func defaultLineEndingChanged(_ sender: NSPopUpButton) {
        guard let raw = sender.selectedItem?.representedObject as? String,
              let ending = LineEnding(rawValue: raw) else { return }
        onDefaultLineEndingChange?(ending)
    }

    // MARK: - Drawing & sync

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }

    func update(left: String, center: String) {
        leftLabel.stringValue = left
        centerLabel.stringValue = center
    }

    /// Re-applies localized control titles after the interface language changed.
    func applyLocalization() {
        localization.refresh()
    }

    /// `isHexMode` is nil when no document is open; both radio buttons are then disabled.
    func syncControls(encodingName: String?, defaultLineEnding: LineEnding,
                      fontFamily: String, fontSize: Int, isHexMode: Bool?,
                      canFormat: Bool = false) {
        formatButton.isEnabled = canFormat
        if let isHexMode {
            asciiRadio.isEnabled = true
            hexRadio.isEnabled = true
            asciiRadio.state = isHexMode ? .off : .on
            hexRadio.state = isHexMode ? .on : .off
        } else {
            asciiRadio.isEnabled = false
            hexRadio.isEnabled = false
            asciiRadio.state = .off
            hexRadio.state = .off
        }

        if let encodingName {
            encodingPopup.selectItem(withTitle: encodingName)
            encodingPopup.toolTip = L10n.f("Encoding of the current document: %@", encodingName)
        } else {
            encodingPopup.toolTip = L10n.t("Encoding of the current document (no document open)")
        }
        encodingPopup.isEnabled = encodingName != nil

        if fontFamily.isEmpty {
            fontPopup.selectItem(at: 0)
        } else if let index = fontFamilies.firstIndex(of: fontFamily) {
            fontPopup.selectItem(at: index)
        } else {
            fontPopup.selectItem(at: 0)
        }
        fontPopup.toolTip = L10n.f("Editor font family: %@", fontPopup.titleOfSelectedItem ?? L10n.t("System Mono"))

        let clampedSize = min(72, max(7, fontSize))
        fontSizePopup.selectItem(withTag: clampedSize)
        fontSizePopup.selectItem(withTitle: "\(clampedSize) pt")
        fontSizePopup.toolTip = L10n.f("Editor font size: %d pt", clampedSize)

        let endingTitle = L10n.f("Default EOL: %@", defaultLineEnding.displayName)
        defaultLineEndingPopup.selectItem(withTitle: endingTitle)
        defaultLineEndingPopup.toolTip = L10n.f("Default line ending for new documents: %@", defaultLineEnding.longName)
    }
}
