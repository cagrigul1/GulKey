import SwiftUI
import Translation

@main
struct GulKeyApp: App {
    var body: some Scene {
        WindowGroup { SetupView() }
    }
}

private struct SetupView: View {
    @State private var languages = Languages.defaultChoices
    @State private var source = Languages.turkish
    @State private var target = Languages.english
    @State private var configuration: TranslationSession.Configuration?
    @State private var preparing = false
    @State private var status: String?
    @State private var practice = ""
    @State private var practiceResult: String?
    @State private var practiceTask: Task<Void, Never>?
    @State private var geminiKey = ""
    @State private var hasGeminiKey = false
    @State private var automaticCloudClipboard = false
    @State private var geminiStatus: String?

    private var route: TranslationRoute {
        Languages.route(from: source, to: target)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Klavyeyi etkinleştir") {
                    Text("Ayarlar → Genel → Klavye → Klavyeler → Yeni Klavye Ekle → GulKey")
                    Text("Sohbette dünya tuşuna basılı tutup GulKey’i seç. Pano ve Gemini çevirisi için klavye ayarlarında Tam Erişime İzin Ver’i aç.")
                }

                Section {
                    languagePicker("Yazdığın dil", selection: $source)
                    languagePicker("Çeviri dili", selection: $target)
                    Button(preparing ? "Diller hazırlanıyor…" : "Dilleri hazırla", action: prepare)
                        .disabled(preparing || route != .apple)
                    if let status { Text(status).foregroundStyle(.secondary) }
                } header: {
                    Text("Çeviri dilleri")
                } footer: {
                    if route == .gemini {
                        Text("Farsça, Kurmancî ve Soranî ile Türkçe arasındaki çeviriler Gemini’de yapılır.")
                    } else if route == .unsupported {
                        Text("Bu dil çifti desteklenmiyor. Farsça veya Kürtçe için karşı dil olarak Türkçe seç.")
                    } else {
                        Text("Apple çevirisi, dil paketleri hazır olduğunda cihazda çalışır.")
                    }
                }

                Section {
                    SecureField("Gemini API anahtarı", text: $geminiKey)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(hasGeminiKey ? "Anahtarı değiştir" : "Kaydet ve Gemini paylaşımına izin ver", action: saveGeminiKey)
                        .disabled(geminiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if hasGeminiKey {
                        Toggle("Pano metnini otomatik olarak Gemini’ye gönder", isOn: Binding(
                            get: { automaticCloudClipboard },
                            set: setAutomaticCloudClipboard
                        ))
                        Button("Kayıtlı anahtarı kaldır", role: .destructive, action: removeGeminiKey)
                    }
                    if let geminiStatus { Text(geminiStatus).foregroundStyle(.secondary) }
                } header: {
                    Text("Gemini çevirisi")
                } footer: {
                    Text("Farsça, Kurmancî ve Soranî çevirisinde mesaj metni Google Gemini’ye gönderilir. Otomatik gönderime izin verirsen klavye açıkken bu dillere benzeyen yeni pano metinleri de dil algılama ve çeviri için gönderilebilir. Klavyede Tam Erişim, internet ve otomatik pano ayarı gerekir.")
                }

                Section("Klavyeyi dene") {
                    TextField("Buraya bir mesaj yaz", text: $practice, axis: .vertical)
                        .lineLimit(2...6)
                    Button(practiceTask == nil ? "Uygulamada çevir" : "Çevriliyor…", action: translatePractice)
                        .disabled(preparing || practiceTask != nil || route == .unsupported || practice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let practiceResult {
                        Text(practiceResult).textSelection(.enabled)
                    }
                    Text("Dil çiftini klavyeden seçip Çevir’e dokun. Gelen mesaj için pano simgesine dokun. Pano çeviri dilini klavyedeki dil menüsünden seç. Otomatik pano çevirisini klavyedeki pano menüsünden açabilirsin.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("GulKey")
            .task {
                refreshGeminiKeyStatus()
                let supported = await Languages.supported()
                if !supported.isEmpty {
                    source = supported.first { Languages.matches($0, source) } ?? supported[0]
                    target = supported.first { Languages.matches($0, target) }
                        ?? supported.first { !Languages.matches($0, source) } ?? source
                    languages = supported
                }
            }
            .onChange(of: practice) { _, _ in clearPracticeTranslation() }
            .onChange(of: source) { _, _ in
                status = nil
                clearPracticeTranslation()
            }
            .onChange(of: target) { _, _ in
                status = nil
                clearPracticeTranslation()
            }
            .onDisappear(perform: clearPracticeTranslation)
            .translationTask(configuration) { session in
                do {
                    try await session.prepareTranslation()
                    if !Task.isCancelled { status = "Diller hazır. Klavyede aynı dil çiftini seç." }
                } catch {
                    if !Task.isCancelled { status = "Dil paketleri hazırlanamadı. Bu dil çiftini ve indirme iznini kontrol edip tekrar dene." }
                }
                preparing = false
            }
        }
    }

    private func languagePicker(_ title: String, selection: Binding<Locale.Language>) -> some View {
        Picker(title, selection: selection) {
            ForEach(languages, id: \.self) { language in
                Text(Languages.name(language)).tag(language)
            }
        }
        .disabled(preparing)
    }

    private func translatePractice() {
        let input = practice
        let from = source
        let to = target
        practiceResult = nil
        practiceTask = Task {
            do {
                let result = try await translateMessage(input, from: from, to: to, allowsCloudAccess: true)
                guard !Task.isCancelled else { return }
                practiceResult = result
            } catch {
                guard !Task.isCancelled else { return }
                practiceResult = (error as? LocalizedError)?.errorDescription
                    ?? "Çeviri yapılamadı. Dil çiftini kontrol edip tekrar dene."
            }
            practiceTask = nil
        }
    }

    private func clearPracticeTranslation() {
        practiceTask?.cancel()
        practiceTask = nil
        practiceResult = nil
    }

    private func refreshGeminiKeyStatus() {
        do {
            hasGeminiKey = try GeminiKeychain.read() != nil
            automaticCloudClipboard = hasGeminiKey ? try GeminiKeychain.automaticClipboardAllowed() : false
            geminiStatus = hasGeminiKey ? "Gemini anahtarı kayıtlı." : nil
        } catch {
            geminiStatus = error.localizedDescription
        }
    }

    private func setAutomaticCloudClipboard(_ enabled: Bool) {
        do {
            try GeminiKeychain.setAutomaticClipboardAllowed(enabled)
            automaticCloudClipboard = enabled
            geminiStatus = enabled ? "Gemini pano izni açık." : "Gemini pano izni kapalı."
        } catch {
            geminiStatus = error.localizedDescription
        }
    }

    private func saveGeminiKey() {
        let key = geminiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.contains(where: { $0.isWhitespace }) else {
            geminiStatus = "Anahtarı arada boşluk olmadan gir."
            return
        }

        do {
            try GeminiKeychain.save(key)
            clearPracticeTranslation()
            geminiKey = ""
            refreshGeminiKeyStatus()
        } catch {
            geminiStatus = error.localizedDescription
        }
    }

    private func removeGeminiKey() {
        do {
            try GeminiKeychain.remove()
            clearPracticeTranslation()
            geminiKey = ""
            refreshGeminiKeyStatus()
        } catch {
            geminiStatus = error.localizedDescription
        }
    }

    private func prepare() {
        guard route == .apple else { return }
        status = nil
        preparing = true
        if let current = configuration, current.source == source, current.target == target {
            configuration?.invalidate()
        } else if #available(iOS 26.4, *) {
            configuration = .init(source: source, target: target, preferredStrategy: .highFidelity)
        } else {
            configuration = .init(source: source, target: target)
        }
    }
}
