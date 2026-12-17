import NaturalLanguage
import Translation
import UIKit

final class KeyboardViewController: UIInputViewController {
    private enum KeyPage {
        case letters, numbers, symbols
    }

    private let preferences = UserDefaults.standard
    private let root = UIStackView()
    private let keys = UIStackView()
    private let languageButton = UIButton(type: .system)
    private let optionsButton = UIButton(type: .system)
    private let pasteControl: UIPasteControl = {
        let configuration = UIPasteControl.Configuration()
        configuration.displayMode = .iconOnly
        return UIPasteControl(configuration: configuration)
    }()
    private let message = UITextView()
    private let insertButton = UIButton(type: .system)

    private var source = Languages.turkish
    private var target = Languages.english
    private var readingLanguage = Languages.turkish
    private var clipboardSourceLanguage: Locale.Language?
    private var languages = Languages.defaultChoices
    private var page = KeyPage.letters
    private var uppercase = false
    private var draft = DraftReplacement()
    private var pendingDraft: DraftReplacement.Plan?
    private var clipboardResult: String?
    private var clipboardChange = 0
    private var clipboardTask: Task<Void, Never>?
    private var translationTask: Task<Void, Never>?
    private var requestID: UUID?
    private var isKeyboardVisible = false

    override func viewDidLoad() {
        super.viewDidLoad()
        if let stored = preferences.string(forKey: "sourceLanguage") { source = .init(identifier: stored) }
        if let stored = preferences.string(forKey: "targetLanguage") { target = .init(identifier: stored) }
        if let stored = preferences.string(forKey: "readingLanguage") { readingLanguage = .init(identifier: stored) }
        if let stored = preferences.string(forKey: "clipboardSourceLanguage") {
            clipboardSourceLanguage = .init(identifier: stored)
        }
        buildInterface()
        Task { [weak self] in
            let supported = await Languages.supported()
            guard let self, !supported.isEmpty else { return }
            source = supported.first { Languages.matches($0, self.source) } ?? supported[0]
            target = supported.first { Languages.matches($0, self.target) }
                ?? supported.first { !Languages.matches($0, self.source) } ?? source
            readingLanguage = supported.first { Languages.matches($0, self.readingLanguage) } ?? source
            if let selected = clipboardSourceLanguage {
                clipboardSourceLanguage = supported.first { Languages.matches($0, selected) }
            }
            languages = supported
            updateMenus()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isKeyboardVisible = true
        updateMenus()
        rebuildKeys()
        watchClipboard()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isKeyboardVisible = false
        clipboardTask?.cancel()
        cancelTranslation()
        draft = DraftReplacement()
        show("Çevirmek için yaz veya sohbet kutusunda metni seç.")
    }

    private func buildInterface() {
        view.backgroundColor = .secondarySystemBackground
        view.tintColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.56, green: 0.89, blue: 0.81, alpha: 1)
                : UIColor(red: 0.03, green: 0.35, blue: 0.30, alpha: 1)
        }

        root.axis = .vertical
        root.spacing = 4
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)
        let keyboardHeight = view.heightAnchor.constraint(equalToConstant: 286)
        keyboardHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            keyboardHeight,
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 5),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -5),
            root.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4)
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

        pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        pasteControl.target = self
        pasteControl.accessibilityLabel = "Panodan çevir"
        let translate = makeButton("Çevir", style: .filled()) { [weak self] in self?.translateDraft() }

        let controls: [UIView] = [languageButton, translate, pasteControl, optionsButton]
        for control in controls {
            toolbar.addArrangedSubview(control)
        }
        toolbar.heightAnchor.constraint(equalToConstant: 39).isActive = true
        pasteControl.widthAnchor.constraint(equalToConstant: 49).isActive = true
        optionsButton.widthAnchor.constraint(equalToConstant: 40).isActive = true
        languageButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
        translate.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        root.addArrangedSubview(toolbar)

        let preview = UIStackView()
        preview.spacing = 5
        preview.alignment = .center
        message.backgroundColor = .tertiarySystemBackground
        message.layer.cornerRadius = 9
        message.font = .preferredFont(forTextStyle: .footnote)
        message.textColor = .label
        message.isEditable = false
        message.isSelectable = false
        message.textContainerInset = UIEdgeInsets(top: 5, left: 5, bottom: 5, right: 5)
        message.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        preview.addArrangedSubview(message)
        message.heightAnchor.constraint(equalToConstant: 49).isActive = true

        configure(insertButton, title: "Ekle", style: .tinted())
        insertButton.addAction(UIAction { [weak self] _ in self?.insertClipboardResult() }, for: .touchUpInside)
        preview.addArrangedSubview(insertButton)
        root.addArrangedSubview(preview)

        keys.axis = .vertical
        keys.spacing = 4
        keys.distribution = .fillEqually
        root.addArrangedSubview(keys)

        show("Çevirmek için yaz veya sohbet kutusunda metni seç.")
        updateMenus()
        rebuildKeys()
    }

    private func configure(_ button: UIButton, title: String, style: UIButton.Configuration) {
        var configuration = style
        configuration.title = title
        configuration.cornerStyle = .medium
        configuration.contentInsets = .init(top: 1, leading: 5, bottom: 1, trailing: 5)
        button.configuration = configuration
    }

    private func makeButton(_ title: String, style: UIButton.Configuration = .plain(), action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        configure(button, title: title, style: style)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func updateMenus() {
        let from = source.languageCode?.identifier.uppercased() ?? "?"
        let to = target.languageCode?.identifier.uppercased() ?? "?"
        configure(languageButton, title: "\(from) → \(to)", style: .tinted())
        languageButton.accessibilityValue = "\(Languages.name(source)) → \(Languages.name(target))"
        languageButton.menu = UIMenu(children: [
            languageMenu("Yazdığın dil", current: source, isSource: true),
            languageMenu("Gönderilecek mesajın dili", current: target, isSource: false),
            clipboardSourceMenu(),
            readingLanguageMenu(),
            UIAction(title: "Dilleri değiştir", image: UIImage(systemName: "arrow.left.arrow.right")) { [weak self] _ in
                guard let self else { return }
                let previousSource = source
                source = target
                target = previousSource
                saveLanguagePair()
            }
        ])

        let automatic = preferences.bool(forKey: "automaticClipboard")
        optionsButton.menu = UIMenu(children: [
            UIAction(title: "Otomatik pano çevirisi", state: automatic ? .on : .off) { [weak self] _ in
                self?.toggleAutomaticClipboard()
            },
            UIAction(title: "Pano erişimi") { [weak self] _ in
                guard let self else { return }
                cancelTranslation()
                show(hasFullAccess
                    ? "Otomatik pano çevirisi klavye ekrandayken çalışır. Gemini için uygulamadaki pano iznini de aç."
                    : "Panoyu kullanmak için Ayarlar’dan GulKey’e Tam Erişim ver.")
            }
        ])
        pasteControl.isHidden = !hasFullAccess
    }

    private func languageMenu(_ title: String, current: Locale.Language, isSource: Bool) -> UIMenu {
        UIMenu(title: title, children: languages.map { language in
            UIAction(title: Languages.name(language), state: Languages.matches(language, current) ? .on : .off) { [weak self] _ in
                guard let self else { return }
                if isSource {
                    source = language
                } else {
                    target = language
                }
                saveLanguagePair()
            }
        })
    }

    private func clipboardSourceMenu() -> UIMenu {
        let automatic = UIAction(title: "Otomatik algıla", state: clipboardSourceLanguage == nil ? .on : .off) { [weak self] _ in
            self?.setClipboardSource(nil)
        }
        let choices = languages.map { language in
            UIAction(title: Languages.name(language), state: clipboardSourceLanguage == language ? .on : .off) { [weak self] _ in
                self?.setClipboardSource(language)
            }
        }
        return UIMenu(title: "Kopyalanan mesajın dili", children: [automatic] + choices)
    }

    private func setClipboardSource(_ language: Locale.Language?) {
        clipboardSourceLanguage = language
        preferences.set(language.map(Languages.identifier), forKey: "clipboardSourceLanguage")
        cancelTranslation()
        updateMenus()
        show(language.map { "Pano kaynak dili · \(Languages.name($0))" } ?? "Pano kaynak dili otomatik algılanacak.")
    }

    private func readingLanguageMenu() -> UIMenu {
        UIMenu(title: "Panodaki mesajı göster", children: languages.map { language in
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
        preferences.set(Languages.identifier(source), forKey: "sourceLanguage")
        preferences.set(Languages.identifier(target), forKey: "targetLanguage")
        cancelTranslation()
        updateMenus()
        show("\(Languages.name(source)) → \(Languages.name(target))")
    }

    private func rebuildKeys() {
        for row in keys.arrangedSubviews {
            keys.removeArrangedSubview(row)
            row.removeFromSuperview()
        }

        let characters: [String]
        switch page {
        case .letters:
            characters = ["qwertyuıop", "asdfghjklş", "zxcvbnmöçüği"]
        case .numbers:
            characters = ["1234567890", "-/:;()₺&@“", ".,?!’+%#"]
        case .symbols:
            characters = ["[]{}#%^*+=", "_\\|~<>€£$¥", ".,?!'…•\""]
        }

        for line in characters {
            let row = makeKeyRow()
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
            keys.addArrangedSubview(row)
        }

        let bottom = UIStackView()
        bottom.spacing = 4
        if needsInputModeSwitchKey {
            let globe = key("◎") {}
            globe.configuration?.image = UIImage(systemName: "globe")
            globe.configuration?.title = nil
            globe.accessibilityLabel = "Sonraki klavye"
            globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
            bottom.addArrangedSubview(globe)
        }
        bottom.addArrangedSubview(key(page == .letters ? "123" : "ABC") { [weak self] in
            guard let self else { return }
            page = page == .letters ? .numbers : .letters
            rebuildKeys()
        })
        bottom.addArrangedSubview(key(page == .letters ? (uppercase ? "⇪" : "⇧") : (page == .numbers ? "#+=" : "123")) { [weak self] in
            guard let self else { return }
            switch page {
            case .letters: uppercase.toggle()
            case .numbers: page = .symbols
            case .symbols: page = .numbers
            }
            rebuildKeys()
        })
        let space = key("Boşluk") { [weak self] in self?.type(" ") }
        space.setContentHuggingPriority(.defaultLow, for: .horizontal)
        bottom.addArrangedSubview(space)
        let delete = key("⌫") { [weak self] in self?.delete() }
        delete.accessibilityLabel = "Sil"
        bottom.addArrangedSubview(delete)
        let newline = key("↵") { [weak self] in self?.type("\n") }
        newline.accessibilityLabel = "Yeni satır"
        bottom.addArrangedSubview(newline)
        for case let button as UIButton in bottom.arrangedSubviews where button !== space {
            button.widthAnchor.constraint(equalToConstant: 39).isActive = true
        }
        keys.addArrangedSubview(bottom)
    }

    private func makeKeyRow() -> UIStackView {
        let row = UIStackView()
        row.spacing = 3
        row.distribution = .fillEqually
        return row
    }

    private func key(_ title: String, action: @escaping () -> Void) -> UIButton {
        var style = UIButton.Configuration.filled()
        style.baseBackgroundColor = .systemBackground
        style.baseForegroundColor = .label
        return makeButton(title, style: style, action: action)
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
        guard let pendingDraft, !pendingDraft.canApply(to: snapshot()) else { return }
        cancelDraftForEdit()
    }

    private func cancelDraftForEdit() {
        guard pendingDraft != nil else { return }
        cancelTranslation()
        show("Taslak değişti. Çevir’e tekrar dokun.")
    }

    private func type(_ text: String) {
        cancelDraftForEdit()
        draft.recordInsertion(text, at: snapshot())
        textDocumentProxy.insertText(text)
    }

    private func delete() {
        cancelDraftForEdit()
        draft.recordDeletion(at: snapshot())
        textDocumentProxy.deleteBackward()
    }

    private func translateDraft() {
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
                guard let replacement = plan.replacement(from: result, at: current) else {
                    keyboard.show("Çeviri boş döndü. Taslak korunuyor.")
                    return
                }

                let proxy = keyboard.textDocumentProxy
                if plan.mode == .typedDraft {
                    for _ in plan.text { proxy.deleteBackward() }
                }
                proxy.insertText(replacement)
                keyboard.draft.recordTranslation(replacement, for: plan)
                keyboard.show("Çeviri yazı kutusunda. Hazır olduğunda gönder.")
            }
        }
    }

    override func paste(itemProviders: [NSItemProvider]) {
        guard hasFullAccess,
              let provider = itemProviders.first(where: { $0.canLoadObject(ofClass: NSString.self) }) else {
            show("Panoda çevrilecek metin yok.")
            return
        }
        clipboardChange = UIPasteboard.general.changeCount
        cancelTranslation()
        let id = UUID()
        requestID = id
        show("Pano okunuyor…")
        provider.loadObject(ofClass: NSString.self) { [weak self] string, _ in
            Task { @MainActor [weak self] in
                guard let self, self.requestID == id, self.isKeyboardVisible else { return }
                self.requestID = nil
                guard let string = string as? NSString else {
                    self.show("Panoda çevrilecek metin yok.")
                    return
                }
                self.translateClipboard(string as String)
            }
        }
    }

    private func toggleAutomaticClipboard() {
        guard hasFullAccess else {
            show("Panoyu kullanmak için Ayarlar’dan GulKey’e Tam Erişim ver.")
            return
        }
        let enabled = !preferences.bool(forKey: "automaticClipboard")
        preferences.set(enabled, forKey: "automaticClipboard")
        updateMenus()
        watchClipboard()
        show(enabled ? "Klavye açıkken pano çevirisi yapılır. Gemini için uygulamadaki pano izni de gerekir." : "Otomatik pano çevirisi kapalı.")
    }

    private func watchClipboard() {
        clipboardTask?.cancel()
        guard isKeyboardVisible, hasFullAccess, preferences.bool(forKey: "automaticClipboard") else { return }
        clipboardChange = UIPasteboard.general.changeCount
        clipboardTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(750)) } catch { return }
                guard let self, isKeyboardVisible, hasFullAccess else { return }
                checkClipboard()
            }
        }
    }

    private func checkClipboard() {
        guard pendingDraft == nil, viewIfLoaded?.window != nil else { return }
        let pasteboard = UIPasteboard.general
        let change = pasteboard.changeCount
        guard clipboardChange != change else { return }
        clipboardChange = change
        if requestID != nil { cancelTranslation() }
        guard pasteboard.hasStrings else {
            show("Panoda çevrilecek metin yok.")
            return
        }
        guard let text = pasteboard.string else {
            show("Pano okunamadı. Pano simgesine dokunarak çevir.")
            return
        }
        translateClipboard(text, automaticChange: change)
    }

    private func translateClipboard(_ text: String, automaticChange: Int? = nil) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            show("Panoda çevrilecek metin yok.")
            return
        }
        let detected = clipboardSourceLanguage == nil
            ? NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue
            : nil
        let clipboardSource = clipboardSourceLanguage ?? resolvedClipboardLanguage(detected)
        let detectsCloudLanguage = clipboardSourceLanguage == nil
            && Languages.requiresCloudDetection(text, recognizedCode: detected, target: readingLanguage)
        let usesCloud = detectsCloudLanguage || Languages.route(from: clipboardSource, to: readingLanguage) == .gemini
        if automaticChange != nil && usesCloud {
            guard (try? GeminiKeychain.automaticClipboardAllowed()) == true else {
                show("Gemini ile otomatik çeviri için uygulamada pano iznini aç veya pano simgesine dokun.")
                return
            }
        }
        startTranslation(
            text, from: clipboardSource, to: readingLanguage, detectsCloudLanguage: detectsCloudLanguage
        ) { keyboard, result in
            if let automaticChange, UIPasteboard.general.changeCount != automaticChange { return }
            keyboard.show(result, insertable: true)
        }
    }

    private func resolvedClipboardLanguage(_ code: String?) -> Locale.Language {
        guard let code, target.languageCode?.identifier != code else { return target }
        return languages.first { $0.languageCode?.identifier == code } ?? target
    }

    private func insertClipboardResult() {
        guard let clipboardResult else { return }
        type(clipboardResult)
        show("Çeviri yazı kutusuna eklendi.")
    }

    private func startTranslation(
        _ text: String,
        from inputLanguage: Locale.Language? = nil,
        to outputLanguage: Locale.Language? = nil,
        draftPlan: DraftReplacement.Plan? = nil,
        detectsCloudLanguage: Bool = false,
        onSuccess: @escaping (KeyboardViewController, String) -> Void
    ) {
        cancelTranslation()
        let id = UUID()
        requestID = id
        pendingDraft = draftPlan
        let from = inputLanguage ?? source
        let to = outputLanguage ?? target
        let allowsCloudAccess = hasFullAccess
        show("Çevriliyor…")
        translationTask = Task { [weak self] in
            do {
                let result: String
                if detectsCloudLanguage {
                    let key = try geminiTranslationKey(allowsCloudAccess: allowsCloudAccess)
                    result = try await GeminiTranslation.detectAndTranslateClipboard(text, key: key)
                } else {
                    result = try await translateMessage(
                        text, from: from, to: to, allowsCloudAccess: allowsCloudAccess
                    )
                }
                guard !Task.isCancelled, let self, requestID == id else { return }
                requestID = nil
                pendingDraft = nil
                onSuccess(self, result)
            } catch {
                guard !Task.isCancelled, let self, requestID == id else { return }
                requestID = nil
                pendingDraft = nil
                let reason = (error as? LocalizedError)?.errorDescription
                show(reason ?? "Çeviri yapılamadı. Dil çiftini kontrol edip tekrar dene.")
            }
        }
    }

    private func cancelTranslation() {
        requestID = nil
        pendingDraft = nil
        translationTask?.cancel()
        translationTask = nil
    }

    private func show(_ text: String, insertable: Bool = false) {
        clipboardResult = insertable ? text : nil
        message.text = text
        message.contentOffset = .zero
        insertButton.isHidden = !insertable
    }
}
