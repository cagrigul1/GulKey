import UIKit

final class KeyboardViewController: UIInputViewController {
    private enum KeyPage {
        case letters, numbers, symbols
    }

    private let preferences = UserDefaults.standard
    private let root = UIStackView()
    private let keys = UIStackView()
    private lazy var keyFeedback = UIImpactFeedbackGenerator(style: .light, view: view)
    private var deleteRepeatTask: Task<Void, Never>?
    private var keyHapticsEnabled: Bool { !preferences.bool(forKey: "disableKeyHaptics") }
    private let preview = UIStackView()
    private var keyLayout = TurkishKeyboardLayout(width: 390, compactHeight: false)
    private var keyboardHeight: NSLayoutConstraint?
    private var toolbarHeight: NSLayoutConstraint?
    private var previewHeight: NSLayoutConstraint?
    private let languageButton = UIButton(type: .system)
    private let optionsButton = UIButton(type: .system)
    private let pasteButton = UIButton(type: .system)
    private let message = UITextView()
    private let insertButton = UIButton(type: .system)
    private let undoButton = UIButton(type: .system)

    private var source: Locale.Language?
    private var target = Languages.english
    private var readingLanguage = Languages.turkish
    private var clipboardSourceLanguage: Locale.Language?
    private var languages = Languages.defaultChoices
    private var page = KeyPage.letters
    private var uppercase = false
    private var draft = DraftReplacement()
    private var pendingDraft: DraftReplacement.Plan?
    private var clipboardResult: String?
    private var clipboardUpdates = ClipboardTranslations()
    private var clipboardSession: String?
    private let clipboardCheckpointKey = "clipboardObservationCheckpoint"
    private var activeAutomaticTicket: ClipboardTranslations.Ticket?
    private var displayedAutomaticTicket: ClipboardTranslations.Ticket?
    private var clipboardDocument: UUID?
    private var undo: DraftReplacement.Undo?
    private var undoExpiry: Task<Void, Never>?
    private var timing: (channel: TranslationTiming.Channel, started: UInt64)?
    private var clipboardTask: Task<Void, Never>?
    private var translationTask: Task<Void, Never>?
    private var requestID: UUID?
    private var lastCorrection: TranslationCorrection?
    private var correctionText: String?
    private var isKeyboardVisible = false

    override func viewDidLoad() {
        super.viewDidLoad()
        if let stored = preferences.string(forKey: "draftSourceLanguage") { source = .init(identifier: stored) }
        if let stored = preferences.string(forKey: "targetLanguage") { target = .init(identifier: stored) }
        if let stored = preferences.string(forKey: "readingLanguage") { readingLanguage = .init(identifier: stored) }
        if let stored = preferences.string(forKey: "clipboardSourceLanguage") {
            clipboardSourceLanguage = .init(identifier: stored)
        }
        buildInterface()
        if let selected = source { source = languages.first { Languages.matches($0, selected) } }
        target = languages.first { Languages.matches($0, target) } ?? Languages.english
        readingLanguage = languages.first { Languages.matches($0, readingLanguage) } ?? Languages.turkish
        if let selected = clipboardSourceLanguage {
            clipboardSourceLanguage = languages.first { Languages.matches($0, selected) }
        }
        updateMenus()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isKeyboardVisible = true
        if keyHapticsEnabled { keyFeedback.prepare() }
        updateMenus()
        rebuildKeys()
        watchClipboard()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.width > 0 else { return }
        let layout = TurkishKeyboardLayout(width: Double(view.bounds.width),
                                           compactHeight: traitCollection.verticalSizeClass == .compact)
        guard layout != keyLayout else { return }
        keyLayout = layout
        rebuildKeys()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isKeyboardVisible = false
        stopRepeatingDelete()
        clipboardTask?.cancel()
        cancelTranslation()
        clearUndo()
        draft = DraftReplacement()
        correctionText = nil
        show("")
    }

    private func buildInterface() {
        view.backgroundColor = .clear
        view.tintColor = UIColor(red: 0.82, green: 0.87, blue: 0.66, alpha: 1)

        let glass = UIGlassEffect(style: .regular)
        glass.tintColor = UIColor(red: 0.30, green: 0.36, blue: 0.19, alpha: 1)
        let panel = UIVisualEffectView(effect: glass)
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.isUserInteractionEnabled = false
        panel.clipsToBounds = true
        panel.layer.cornerCurve = .continuous
        panel.layer.cornerRadius = 24
        panel.layer.borderWidth = 1
        panel.layer.borderColor = UIColor(red: 0.68, green: 0.73, blue: 0.49, alpha: 0.27).cgColor
        // A dark olive backing keeps the controls readable against light host apps.
        panel.contentView.backgroundColor = UIColor(red: 0.15, green: 0.19, blue: 0.09, alpha: 0.82)
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 2),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -2),
            panel.topAnchor.constraint(equalTo: view.topAnchor, constant: 2),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -1),
        ])

        root.axis = .vertical
        root.spacing = CGFloat(TurkishKeyboardLayout.sectionSpacing)
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)
        let height = view.heightAnchor.constraint(equalToConstant: CGFloat(keyLayout.height(rowCount: 4, showsPreview: false)))
        height.priority = .defaultHigh
        keyboardHeight = height
        let side = CGFloat(TurkishKeyboardLayout.horizontalInset)
        let edge = CGFloat(TurkishKeyboardLayout.verticalInset)
        NSLayoutConstraint.activate([
            height,
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: side),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -side),
            root.topAnchor.constraint(equalTo: view.topAnchor, constant: edge),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -edge)
        ])

        let toolbar = UIStackView()
        toolbar.spacing = 4
        toolbar.alignment = .fill
        configure(languageButton, title: "", style: .tinted())
        languageButton.showsMenuAsPrimaryAction = true
        languageButton.accessibilityLabel = "Çeviri dilleri"
        configure(optionsButton, title: "•••", style: .plain())
        optionsButton.accessibilityLabel = "Pano ayarları"
        optionsButton.showsMenuAsPrimaryAction = true

        var pasteStyle = UIButton.Configuration.tinted()
        pasteStyle.image = UIImage(systemName: "document.on.clipboard")
        configure(pasteButton, title: "", style: pasteStyle)
        pasteButton.accessibilityLabel = "Panodan çevir"
        pasteButton.addAction(UIAction { [weak self] _ in
            self?.translatePasteboard()
        }, for: .touchUpInside)
        let translate = makeButton("Çevir", style: .filled()) { [weak self] in self?.translateDraft() }

        let controls: [UIView] = [languageButton, translate, pasteButton, optionsButton]
        for control in controls {
            toolbar.addArrangedSubview(control)
        }
        let barHeight = toolbar.heightAnchor.constraint(equalToConstant: CGFloat(keyLayout.toolbarHeight))
        toolbarHeight = barHeight
        barHeight.isActive = true
        pasteButton.widthAnchor.constraint(equalToConstant: 49).isActive = true
        optionsButton.widthAnchor.constraint(equalToConstant: 40).isActive = true
        languageButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        translate.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        root.addArrangedSubview(toolbar)

        preview.spacing = 5
        preview.alignment = .fill
        preview.isHidden = true
        preview.clipsToBounds = true
        let resultHeight = preview.heightAnchor.constraint(equalToConstant: CGFloat(keyLayout.previewHeight))
        resultHeight.priority = .defaultHigh
        previewHeight = resultHeight
        resultHeight.isActive = true
        message.backgroundColor = UIColor(white: 0, alpha: 0.28)
        message.layer.cornerRadius = 9
        message.font = .preferredFont(forTextStyle: .footnote)
        message.textColor = .white
        message.isEditable = false
        message.isSelectable = false
        message.textContainerInset = UIEdgeInsets(top: 5, left: 5, bottom: 5, right: 5)
        message.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        preview.addArrangedSubview(message)

        configure(insertButton, title: "Ekle", style: .tinted())
        insertButton.addAction(UIAction { [weak self] _ in self?.insertClipboardResult() }, for: .touchUpInside)
        preview.addArrangedSubview(insertButton)
        configure(undoButton, title: "Geri al", style: .tinted())
        undoButton.addAction(UIAction { [weak self] _ in self?.undoTranslation() }, for: .touchUpInside)
        undoButton.isHidden = true
        preview.addArrangedSubview(undoButton)
        root.addArrangedSubview(preview)

        keys.axis = .vertical
        keys.spacing = 0
        keys.distribution = .fillEqually
        root.addArrangedSubview(keys)

        show("")
        rebuildKeys()
    }

    private func configure(_ button: UIButton, title: String, style: UIButton.Configuration) {
        var configuration = style
        configuration.title = title
        configuration.cornerStyle = .medium
        configuration.contentInsets = .init(top: 1, leading: 3, bottom: 1, trailing: 3)
        configuration.titleLineBreakMode = .byClipping
        button.configuration = configuration
    }

    private func makeButton(_ title: String, style: UIButton.Configuration = .plain(), action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        configure(button, title: title, style: style)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func updateMenus() {
        let from = source?.languageCode?.identifier.uppercased() ?? "Oto"
        let to = target.languageCode?.identifier.uppercased() ?? "?"
        configure(languageButton, title: "\(from) → \(to)", style: .tinted())
        let sourceName = source.map(Languages.name) ?? "Otomatik algıla"
        languageButton.accessibilityValue = "\(sourceName) → \(Languages.name(target))"
        languageButton.menu = UIMenu(children: [
            sourceLanguageMenu("Yazdığın dil", selected: source) { [weak self] language in
                self?.source = language
                self?.saveLanguagePair()
            },
            targetLanguageMenu(),
            sourceLanguageMenu("Pano kaynak dili", selected: clipboardSourceLanguage) { [weak self] language in
                self?.setClipboardSource(language)
            },
            readingLanguageMenu(),
            UIAction(title: "Dilleri değiştir", image: UIImage(systemName: "arrow.left.arrow.right"),
                     attributes: source == nil ? .disabled : []) { [weak self] _ in
                guard let self, let previousSource = source else { return }
                source = target
                target = previousSource
                saveLanguagePair()
            }
        ])

        let automatic = TranslationPreferences.automaticClipboard
        var actions = [
            UIAction(title: "Otomatik pano çevirisi", state: automatic ? .on : .off) { [weak self] _ in
                self?.toggleAutomaticClipboard()
            }
        ]
        if correctionText != nil {
            actions += [
                UIAction(title: "Düzeltme metnini temizle") { [weak self] _ in
                    self?.correctionText = ""
                    self?.updateCorrectionPreview()
                },
                UIAction(title: "Düzeltmeyi iptal et") { [weak self] _ in
                    self?.correctionText = nil
                    self?.show("Düzeltme iptal edildi.")
                }
            ]
        } else if lastCorrection != nil {
            actions.append(UIAction(title: "Çeviriyi düzelt") { [weak self] _ in
                self?.beginCorrection()
            })
        }
        actions.append(UIAction(title: "Tuş titreşimi", state: keyHapticsEnabled ? .on : .off) { [weak self] _ in
            guard let self else { return }
            preferences.set(keyHapticsEnabled, forKey: "disableKeyHaptics")
            if keyHapticsEnabled { keyFeedback.prepare() }
            updateMenus()
        })
        optionsButton.menu = UIMenu(children: actions)
    }

    private func targetLanguageMenu() -> UIMenu {
        UIMenu(title: "Gönderilecek mesajın dili", children: languages.map { language in
            UIAction(title: Languages.name(language), state: Languages.matches(language, target) ? .on : .off) { [weak self] _ in
                self?.target = language
                self?.saveLanguagePair()
            }
        })
    }

    private func sourceLanguageMenu(
        _ title: String, selected: Locale.Language?, onSelect: @escaping (Locale.Language?) -> Void
    ) -> UIMenu {
        let automatic = UIAction(title: "Otomatik algıla", state: selected == nil ? .on : .off) { _ in
            onSelect(nil)
        }
        let choices = languages.map { language in
            UIAction(title: Languages.name(language), state: selected == language ? .on : .off) { _ in
                onSelect(language)
            }
        }
        return UIMenu(title: title, children: [automatic] + choices)
    }

    private func setClipboardSource(_ language: Locale.Language?) {
        clipboardSourceLanguage = language
        preferences.set(language.map(Languages.identifier), forKey: "clipboardSourceLanguage")
        cancelTranslation()
        updateMenus()
        show(language.map { "Pano kaynak dili · \(Languages.name($0))" } ?? "Pano kaynak dili otomatik algılanacak.")
    }

    private func readingLanguageMenu() -> UIMenu {
        UIMenu(title: "Pano çeviri dili", children: languages.map { language in
            UIAction(title: Languages.name(language), state: Languages.matches(language, readingLanguage) ? .on : .off) { [weak self] _ in
                guard let self else { return }
                readingLanguage = language
                preferences.set(Languages.identifier(language), forKey: "readingLanguage")
                cancelTranslation()
                updateMenus()
                show("Pano çeviri dili · \(Languages.name(language))")
            }
        })
    }

    private func saveLanguagePair() {
        preferences.set(source.map(Languages.identifier), forKey: "draftSourceLanguage")
        preferences.set(Languages.identifier(target), forKey: "targetLanguage")
        cancelTranslation()
        updateMenus()
        let sourceName = source.map(Languages.name) ?? "Otomatik algıla"
        show("\(sourceName) → \(Languages.name(target))")
    }

    private func rebuildKeys() {
        stopRepeatingDelete()
        for row in keys.arrangedSubviews {
            keys.removeArrangedSubview(row)
            row.removeFromSuperview()
        }

        let characters: [String]
        switch page {
        case .letters:
            characters = keyLayout.letterRows
        case .numbers:
            characters = ["1234567890", "-/:;()₺&@“", ".,?!’+%#"]
        case .symbols:
            characters = ["[]{}#%^*+=", "_\\|~<>€£$¥", ".,?!'…•\""]
        }

        for (index, line) in characters.enumerated() {
            let row = makeKeyRow()
            if index == 1 {
                row.isLayoutMarginsRelativeArrangement = true
                let inset = CGFloat(keyLayout.secondRowInset)
                row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: inset, bottom: 0, trailing: inset)
            }
            if index == 2 {
                let shift = key(page == .letters ? (uppercase ? "⇪" : "⇧") : (page == .numbers ? "#+=" : "123"), special: true) { [weak self] in
                    self?.toggleShiftOrSymbols()
                }
                shift.accessibilityLabel = page == .letters ? "Büyük harf" : "Sayı ve simgeleri değiştir"
                row.addArrangedSubview(shift)
            }
            for character in line {
                let value = String(character)
                let output = uppercase && page == .letters
                    ? value.uppercased(with: Locale(identifier: "tr"))
                    : value
                row.addArrangedSubview(key(output) { [weak self] in
                    self?.type(output)
                    guard let self, uppercase, page == .letters else { return }
                    uppercase = false
                    rebuildKeys()
                })
            }
            if index == 2 {
                let delete = key("⌫", special: true) { [weak self] in self?.delete() }
                delete.accessibilityLabel = "Sil"
                let hold = UILongPressGestureRecognizer(target: self, action: #selector(handleDeleteHold(_:)))
                hold.minimumPressDuration = 0.40
                hold.cancelsTouchesInView = true
                delete.addGestureRecognizer(hold)
                row.addArrangedSubview(delete)
            }
            keys.addArrangedSubview(row)
        }

        let bottom = UIStackView()
        bottom.spacing = 0
        if needsInputModeSwitchKey {
            let globe = key("◎") {}
            globe.configuration?.image = UIImage(systemName: "globe")
            globe.configuration?.title = nil
            globe.accessibilityLabel = "Sonraki klavye"
            globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
            bottom.addArrangedSubview(globe)
        }
        bottom.addArrangedSubview(key(page == .letters ? "123" : "ABC", special: true) { [weak self] in
            guard let self else { return }
            page = page == .letters ? .numbers : .letters
            rebuildKeys()
        })
        let space = key("Boşluk") { [weak self] in self?.type(" ") }
        space.setContentHuggingPriority(.defaultLow, for: .horizontal)
        bottom.addArrangedSubview(space)
        let newline = key("↵", special: true) { [weak self] in self?.type("\n") }
        newline.accessibilityLabel = "Yeni satır"
        bottom.addArrangedSubview(newline)
        for case let button as UIButton in bottom.arrangedSubviews where button !== space {
            button.widthAnchor.constraint(equalToConstant: CGFloat(keyLayout.specialKeyWidth)).isActive = true
        }
        keys.addArrangedSubview(bottom)
        updateKeyboardHeight()
    }

    private func makeKeyRow() -> UIStackView {
        let row = UIStackView()
        row.spacing = 0
        row.distribution = .fillEqually
        return row
    }

    private func toggleShiftOrSymbols() {
        switch page {
        case .letters: uppercase.toggle()
        case .numbers: page = .symbols
        case .symbols: page = .numbers
        }
        rebuildKeys()
    }

    private func key(_ title: String, special: Bool = false, action: @escaping () -> Void) -> UIButton {
        var style = UIButton.Configuration.filled()
        style.baseBackgroundColor = special
            ? UIColor(red: 0.25, green: 0.30, blue: 0.17, alpha: 0.97)
            : UIColor(red: 0.34, green: 0.39, blue: 0.25, alpha: 0.94)
        style.baseForegroundColor = .white
        style.background.strokeColor = UIColor(red: 0.79, green: 0.83, blue: 0.63, alpha: 0.22)
        style.background.strokeWidth = 0.75
        style.background.backgroundInsets = NSDirectionalEdgeInsets(top: 3, leading: 2, bottom: 3, trailing: 2)
        let fontSize = title.count > 1 ? 15 : CGFloat(keyLayout.letterSize)
        style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: fontSize, weight: special ? .semibold : .regular)
            return outgoing
        }
        let button = makeButton(title, style: style, action: action)
        button.addAction(UIAction { [weak self] _ in
            guard let self, keyHapticsEnabled else { return }
            keyFeedback.impactOccurred()
            keyFeedback.prepare()
        }, for: .touchDown)
        return button
    }

    private func updateKeyboardHeight() {
        toolbarHeight?.constant = CGFloat(keyLayout.toolbarHeight)
        previewHeight?.constant = CGFloat(keyLayout.previewHeight)
        keyboardHeight?.constant = CGFloat(keyLayout.height(rowCount: keys.arrangedSubviews.count,
                                                            showsPreview: !preview.isHidden))
    }

    private func updatePreviewVisibility() {
        let isEmpty = (message.text ?? "").isEmpty && insertButton.isHidden && undoButton.isHidden
        guard preview.isHidden != isEmpty else { return }
        preview.isHidden = isEmpty
        updateKeyboardHeight()
    }

    private func clearWritingStatus() {
        guard requestID == nil, clipboardResult == nil, !(message.text ?? "").isEmpty else { return }
        show("")
    }

    private func snapshot() -> DraftSnapshot {
        let proxy = textDocumentProxy
        return DraftSnapshot(
            document: proxy.documentIdentifier,
            before: proxy.documentContextBeforeInput,
            selection: proxy.selectedText,
            after: proxy.documentContextAfterInput,
            hasText: proxy.hasText
        )
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        cancelDraftIfChanged()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        cancelDraftIfChanged()
    }

    private func cancelDraftIfChanged() {
        let current = snapshot()
        if let undo, !undo.canApply(to: current) { clearUndo() }
        if let clipboardDocument, clipboardDocument != current.document, correctionText == nil {
            show("Pano çevirisi için yeni metni kopyala.")
        }
        guard let pendingDraft, !pendingDraft.canApply(to: current) else { return }
        cancelDraftForEdit()
    }

    private func cancelDraftForEdit() {
        guard pendingDraft != nil else { return }
        cancelTranslation()
        show("Taslak değişti. Çevir’e tekrar dokun.")
    }

    private func type(_ text: String) {
        if let correctionText {
            if correctionText.utf16.count + text.utf16.count <= 2400 {
                self.correctionText = correctionText + text
                updateCorrectionPreview()
            }
            return
        }
        clearUndo()
        clearWritingStatus()
        cancelDraftForEdit()
        draft.recordInsertion(text, at: snapshot())
        textDocumentProxy.insertText(text)
    }

    @objc private func handleDeleteHold(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            stopRepeatingDelete()
            guard isKeyboardVisible else { return }
            let initial = snapshot()
            let target: DeleteRepeatTarget = correctionText == nil ? .draft(initial.document) : .correction
            guard target.canRepeat(in: initial, correction: correctionText) else { return }
            delete()
            deleteRepeatTask = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(95)) } catch { return }
                    guard let self, isKeyboardVisible,
                          target.canRepeat(in: snapshot(), correction: correctionText) else { return }
                    delete()
                }
            }
        case .changed:
            if let button = recognizer.view, !button.bounds.contains(recognizer.location(in: button)) {
                stopRepeatingDelete()
            }
        case .ended, .cancelled, .failed:
            stopRepeatingDelete()
        default:
            break
        }
    }

    private func stopRepeatingDelete() {
        deleteRepeatTask?.cancel()
        deleteRepeatTask = nil
    }

    private func delete() {
        if let correctionText {
            self.correctionText = String(correctionText.dropLast())
            updateCorrectionPreview()
            return
        }
        clearUndo()
        clearWritingStatus()
        cancelDraftForEdit()
        draft.recordDeletion(at: snapshot())
        textDocumentProxy.deleteBackward()
    }

    private func translateDraft() {
        guard correctionText == nil else { return }
        switch draft.decision(at: snapshot()) {
        case .empty:
            cancelTranslation()
            show("Çevirmek için yaz veya sohbet kutusunda metni seç.")
        case .selectText:
            cancelTranslation()
            show("Hazır taslağı çevirmek için sohbet kutusunda metni seç.")
        case .translate(let plan):
            startTranslation(plan.text, draftPlan: plan) { keyboard, result in
                let current = keyboard.snapshot()
                guard plan.canApply(to: current) else {
                    keyboard.show("Taslak değişti. Çevir’e tekrar dokun.")
                    return
                }
                guard let replacement = plan.replacement(from: result.translation, at: current) else {
                    keyboard.show("Çeviri boş döndü. Taslak korunuyor.")
                    return
                }

                keyboard.clearUndo()
                let proxy = keyboard.textDocumentProxy
                if plan.mode == .typedDraft {
                    for _ in plan.text { proxy.deleteBackward() }
                }
                proxy.insertText(replacement)
                keyboard.draft.recordTranslation(replacement, for: plan)
                keyboard.show("Çeviri yazı kutusunda.")
                if let undo = plan.undo(after: replacement, at: keyboard.snapshot()) {
                    keyboard.offerUndo(undo)
                }
                keyboard.offerCorrection(for: plan.text, to: Languages.code(keyboard.target), result: result)
            }
        }
    }

    private func translatePasteboard() {
        guard isKeyboardVisible, correctionText == nil else { return }
        guard hasFullAccess else {
            show("Panoyu kullanmak için Ayarlar’dan GulKey’e Tam Erişim ver.")
            return
        }

        cancelTranslation()
        let document = textDocumentProxy.documentIdentifier
        let pasteboard = UIPasteboard.general
        // A tap requests the clipboard directly, even if UIKit hasn't identified text yet.
        let text = ClipboardTranslations.firstText(in: pasteboard.strings)
        guard isKeyboardVisible, hasFullAccess,
              textDocumentProxy.documentIdentifier == document else { return }
        guard let text else {
            show("Pano metni okunamadı. iOS izin sorarsa izin ver veya GulKey kestirmesini kullan.")
            return
        }
        if let session = TranslationPreferences.clipboardConsentSession {
            let revision = pasteboard.changeCount
            clipboardSession = session
            clipboardUpdates.reset(to: revision)
            saveClipboardCheckpoint(revision)
        }
        translateClipboard(text)
    }

    private func toggleAutomaticClipboard() {
        guard hasFullAccess else {
            show("Panoyu kullanmak için Ayarlar’dan GulKey’e Tam Erişim ver.")
            return
        }
        guard correctionText == nil else { return }
        let enabled = !TranslationPreferences.automaticClipboard
        guard TranslationPreferences.setAutomaticClipboard(enabled) else {
            show("Pano tercihi kaydedilemedi.")
            return
        }
        if !enabled, activeAutomaticTicket != nil { cancelTranslation() }
        updateMenus()
        watchClipboard()
        show(enabled ? "Klavye açıkken yeni pano metni çeviri servisine gönderilir." : "Otomatik pano çevirisi kapalı.")
    }

    private func watchClipboard() {
        clipboardTask?.cancel()
        clipboardSession = nil
        guard isKeyboardVisible, hasFullAccess else { return }
        primeClipboardObservation()
        clipboardTask = Task { [weak self] in
            var delay = Duration.milliseconds(250)
            while !Task.isCancelled {
                do { try await Task.sleep(for: delay) } catch { return }
                guard let self, isKeyboardVisible else { return }
                checkClipboard()
                delay = .milliseconds(750)
            }
        }
    }

    private var canReadAutomaticClipboard: Bool {
        isKeyboardVisible && hasFullAccess && viewIfLoaded?.window != nil
    }

    private func saveClipboardCheckpoint(_ revision: Int) {
        guard let clipboardSession else { return }
        preferences.set(["session": clipboardSession, "revision": revision], forKey: clipboardCheckpointKey)
    }

    private func primeClipboardObservation() {
        guard let session = TranslationPreferences.clipboardConsentSession else {
            clipboardSession = nil
            return
        }
        guard clipboardSession != session else { return }
        let saved = preferences.dictionary(forKey: clipboardCheckpointKey)
        let checkpoint = saved?["session"] as? String == session ? saved?["revision"] as? Int : nil
        clipboardSession = session
        saveClipboardCheckpoint(clipboardUpdates.resume(current: UIPasteboard.general.changeCount,
                                                        checkpoint: checkpoint))
    }

    private func checkClipboard() {
        guard canReadAutomaticClipboard else { return }
        primeClipboardObservation()
        guard clipboardSession != nil else { return }
        let pasteboard = UIPasteboard.general
        let revision = pasteboard.changeCount
        let foregroundBusy = correctionText != nil || (requestID != nil && activeAutomaticTicket == nil)
        guard let ticket = clipboardUpdates.next(revision: revision,
                                                 document: textDocumentProxy.documentIdentifier,
                                                 enabled: true, foregroundBusy: foregroundBusy) else { return }
        if activeAutomaticTicket != nil { cancelTranslation() }
        let text = pasteboard.hasStrings ? ClipboardTranslations.firstText(in: pasteboard.strings) : nil
        guard clipboardTicketIsCurrent(ticket) else {
            clipboardUpdates.retry(ticket)
            return
        }
        guard let text else {
            if !clipboardUpdates.recordReadFailure(ticket) {
                show("Pano okunamadı. Pano simgesine dokunarak çevir.")
            }
            return
        }
        translateClipboard(text, automatic: ticket)
    }

    private func clipboardTicketIsCurrent(_ ticket: ClipboardTranslations.Ticket) -> Bool {
        guard canReadAutomaticClipboard, let clipboardSession,
              TranslationPreferences.clipboardConsentSession == clipboardSession else { return false }
        return ticket.isCurrent(revision: UIPasteboard.general.changeCount,
                                document: textDocumentProxy.documentIdentifier, enabled: true)
    }

    private func translateClipboard(_ text: String, automatic: ClipboardTranslations.Ticket? = nil) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            if let automatic { saveClipboardCheckpoint(automatic.revision) }
            show("Panoda çevrilecek metin yok.")
            return
        }
        let to = readingLanguage
        let document = textDocumentProxy.documentIdentifier
        startTranslation(text, from: clipboardSourceLanguage, to: to, automatic: automatic) { keyboard, result in
            keyboard.show(result.translation, insertable: true)
            keyboard.displayedAutomaticTicket = automatic
            keyboard.clipboardDocument = document
            keyboard.offerCorrection(for: text, to: Languages.code(to), result: result)
        }
    }

    private func offerUndo(_ action: DraftReplacement.Undo) {
        undo = action
        undoButton.isHidden = false
        updatePreviewVisibility()
        undoExpiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            self?.clearUndo()
        }
    }

    private func clearUndo() {
        undo = nil
        undoExpiry?.cancel()
        undoExpiry = nil
        undoButton.isHidden = true
        updatePreviewVisibility()
    }

    private func undoTranslation() {
        let current = snapshot()
        guard let undo, undo.canApply(to: current), correctionText == nil else {
            clearUndo()
            return
        }
        clearUndo()
        cancelTranslation()
        let proxy = textDocumentProxy
        for _ in 0..<undo.characterCount { proxy.deleteBackward() }
        proxy.insertText(undo.original)
        draft.recordUndo(undo, in: current.document)
        show("Özgün metin geri geldi.")
    }

    private func offerCorrection(for text: String, to: String, result: CloudTranslation.Result) {
        guard TranslationRoute.languageCodes.contains(result.sourceLanguage) else { return }
        lastCorrection = .init(from: result.sourceLanguage, to: to, source: text, translation: result.translation)
        updateMenus()
    }

    private func beginCorrection() {
        guard let lastCorrection else { return }
        clearUndo()
        cancelTranslation()
        clipboardResult = nil
        correctionText = lastCorrection.translation
        updateMenus()
        updateCorrectionPreview()
    }

    private func updateCorrectionPreview() {
        message.text = correctionText
        message.accessibilityLabel = "Düzeltme metni"
        configure(insertButton, title: "Hatırla", style: .tinted())
        insertButton.isHidden = false
        updatePreviewVisibility()
    }

    private func insertClipboardResult() {
        if let correctionText, let lastCorrection {
            let corrected = correctionText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !corrected.isEmpty else { return }
            let saved = TranslationPreferences.remember(.init(
                from: lastCorrection.from, to: lastCorrection.to,
                source: lastCorrection.source, translation: corrected
            ))
            if saved {
                self.correctionText = nil
                show("Tercihin kaydedildi.")
            }
            return
        }
        guard let clipboardResult, clipboardDocument == textDocumentProxy.documentIdentifier else { return }
        if let displayedAutomaticTicket, !clipboardTicketIsCurrent(displayedAutomaticTicket) {
            show("Pano değişti. Yeni çeviri hazırlanıyor.")
            return
        }
        type(clipboardResult)
        show("Çeviri yazı kutusuna eklendi.")
    }

    private func startTranslation(
        _ text: String,
        from inputLanguage: Locale.Language? = nil,
        to outputLanguage: Locale.Language? = nil,
        draftPlan: DraftReplacement.Plan? = nil,
        automatic: ClipboardTranslations.Ticket? = nil,
        onSuccess: @escaping (KeyboardViewController, CloudTranslation.Result) -> Void
    ) {
        cancelTranslation()
        let id = UUID()
        requestID = id
        pendingDraft = draftPlan
        activeAutomaticTicket = automatic
        timing = (draftPlan != nil ? .keyboard : automatic == nil ? .clipboard : .automaticClipboard,
                  TranslationTiming.now)
        let document = textDocumentProxy.documentIdentifier
        let from = draftPlan == nil ? inputLanguage : source
        let to = outputLanguage ?? target
        let allowsCloudAccess = hasFullAccess
        show("Çevriliyor…")
        translationTask = Task { [weak self] in
            do {
                let result = try await translateMessage(text, from: from, to: to, allowsCloudAccess: allowsCloudAccess)
                guard !Task.isCancelled, let self, requestID == id else { return }
                guard requestStillVisible(in: document, automatic: automatic) else {
                    if let automatic { clipboardUpdates.retry(automatic) }
                    finishTranslation(.cancelled)
                    return
                }
                if let draftPlan, !draftPlan.canApply(to: snapshot()) {
                    finishTranslation(.cancelled)
                    show("Taslak değişti. Çevir’e tekrar dokun.")
                    return
                }
                pendingDraft = nil
                if let automatic { saveClipboardCheckpoint(automatic.revision) }
                onSuccess(self, result)
                finishTranslation(.succeeded)
            } catch {
                guard !Task.isCancelled, let self, requestID == id else { return }
                guard requestStillVisible(in: document, automatic: automatic) else {
                    if let automatic { clipboardUpdates.retry(automatic) }
                    finishTranslation(.cancelled)
                    return
                }
                if let automatic { saveClipboardCheckpoint(automatic.revision) }
                finishTranslation(.failed)
                show(error.localizedDescription)
            }
        }
    }

    private func requestStillVisible(in document: UUID, automatic: ClipboardTranslations.Ticket?) -> Bool {
        guard isKeyboardVisible, textDocumentProxy.documentIdentifier == document else { return false }
        return automatic.map(clipboardTicketIsCurrent) ?? true
    }

    private func finishTranslation(_ outcome: TranslationTiming.Outcome) {
        requestID = nil
        pendingDraft = nil
        activeAutomaticTicket = nil
        translationTask = nil
        if let timing {
            self.timing = nil
            TranslationPreferences.recordTiming(.init(channel: timing.channel, outcome: outcome,
                                                       startedAt: timing.started))
        }
    }

    private func cancelTranslation() {
        translationTask?.cancel()
        finishTranslation(.cancelled)
    }

    private func show(_ text: String, insertable: Bool = false) {
        lastCorrection = nil
        clipboardResult = insertable ? text : nil
        displayedAutomaticTicket = nil
        clipboardDocument = nil
        configure(insertButton, title: "Ekle", style: .tinted())
        message.accessibilityLabel = nil
        message.text = text
        message.contentOffset = .zero
        insertButton.isHidden = !insertable
        updatePreviewVisibility()
        updateMenus()
    }
}
