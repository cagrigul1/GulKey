import SwiftUI

@main
struct GulKeyApp: App {
    var body: some Scene {
        WindowGroup { SetupView() }
    }
}

private struct SetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var source: Locale.Language?
    @State private var target = Languages.english
    @State private var input = ""
    @State private var response: CloudTranslation.Result?
    @State private var correction = ""
    @State private var status: String?
    @State private var pending: Task<Void, Never>?
    @State private var automaticClipboard = false
    @State private var timings: [TranslationTiming] = []
    @State private var timingStart: UInt64?
    @State private var confirmSharing = false
    @State private var sendingFeedback = false
    @State private var sharedFeedback = false

    var body: some View {
        NavigationStack {
            Form {
                Section("GulKey’i aç") {
                    Text("Ayarlar → Genel → Klavye → Klavyeler → Yeni Klavye Ekle → GulKey")
                    Text("İnternet üzerinden çeviri için GulKey ayarlarında Tam Erişime İzin Ver’i aç.")
                        .foregroundStyle(.secondary)
                }
                Section {
                    Picker("Yazdığın dil", selection: $source) {
                        Text("Otomatik algıla").tag(nil as Locale.Language?)
                        ForEach(Languages.defaultChoices, id: \.self) { language in
                            Text(Languages.name(language)).tag(Optional(language))
                        }
                    }
                    Picker("Çeviri dili", selection: $target) { languageChoices }
                    TextField("Çevrilecek mesaj", text: $input, axis: .vertical).lineLimit(2...5)
                    Button(pending == nil ? "Çevir" : "Çevriliyor…", action: translate)
                        .disabled(pending != nil || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if response != nil {
                        TextField("Çeviri", text: $correction, axis: .vertical).lineLimit(2...5)
                            .onChange(of: correction) { _, _ in sharedFeedback = false }
                        Button("Tercihimi hatırla", action: saveCorrection)
                            .disabled(correction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button("Kalite incelemesine gönder") { confirmSharing = true }
                            .disabled(sendingFeedback || sharedFeedback || correction == response?.translation ||
                                      correction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if let status { Text(status).foregroundStyle(.secondary) }
                } header: {
                    Text("Çeviriyi dene")
                }
                Section {
                    Toggle("Kopyalanan metni otomatik çevir", isOn: $automaticClipboard)
                        .onChange(of: automaticClipboard) { _, enabled in
                            if !TranslationPreferences.setAutomaticClipboard(enabled) {
                                automaticClipboard = TranslationPreferences.automaticClipboard
                                status = "Pano tercihi kaydedilemedi."
                            }
                        }
                } header: {
                    Text("Pano")
                } footer: {
                    Text("GulKey klavyesi açıkken yeni pano metni, çeviri için çevrimiçi servise gönderilir. Açtığında iOS yapıştırma izni isteyebilir.")
                }
                Section("GulKey ile Çevir kestirmesi") {
                    NavigationLink("Arkaya Dokun kurulumu") {
                        ClipboardShortcutSetupView()
                    }
                }
                Section {
                    if let latest = timings.first {
                        LabeledContent("Son işlem", value: "\(latest.milliseconds) ms · \(timingStatus(latest.outcome))")
                        if let average = TranslationTiming.averageSuccessful(in: timings) {
                            LabeledContent("Başarılı çeviri ortalaması", value: "\(average) ms")
                        }
                        LabeledContent("Son ölçümlerde başarılı", value: "\(timings.filter { $0.outcome == .succeeded }.count) / \(timings.count)")
                        Button("Ölçümleri yenile", action: refreshTimings)
                    } else {
                        Text("Henüz ölçüm yok.")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Çeviri hızı")
                } footer: {
                    Text("Bu cihazda son 30 işlemin yalnızca işlem türü, süresi ve sonucu saklanır. Mesaj içeriği bu ölçümlere eklenmez.")
                }
            }
            .navigationTitle("GulKey")
            .confirmationDialog("Düzeltmeyi paylaş", isPresented: $confirmSharing, titleVisibility: .visible) {
                Button("Bu örneği gönder", action: shareCorrection)
                Button("Vazgeç", role: .cancel) {}
            } message: {
                Text("Bu mesaj, ilk çeviri ve düzeltmen kalite incelemesi için gönderilecek. Başka mesajlar paylaşılmaz.")
            }
            .task {
                automaticClipboard = TranslationPreferences.automaticClipboard
                refreshTimings()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshTimings() }
            }
            .onChange(of: input) { _, _ in reset() }
            .onChange(of: source) { _, _ in reset() }
            .onChange(of: target) { _, _ in reset() }
            .onDisappear(perform: reset)
        }
    }

    private var languageChoices: some View {
        ForEach(Languages.defaultChoices, id: \.self) { language in
            Text(Languages.name(language)).tag(language)
        }
    }

    private func translate() {
        let text = input
        let from = source
        let to = target
        reset()
        timingStart = TranslationTiming.now
        pending = Task {
            do {
                let result = try await translateMessage(text, from: from, to: to, allowsCloudAccess: true)
                guard !Task.isCancelled else { return }
                response = result
                correction = result.translation
                finishTiming(.succeeded)
            } catch {
                guard !Task.isCancelled else { return }
                status = error.localizedDescription
                finishTiming(.failed)
            }
            pending = nil
        }
    }

    private func reset() {
        pending?.cancel()
        finishTiming(.cancelled)
        pending = nil
        status = nil
        response = nil
        correction = ""
        sharedFeedback = false
    }

    private func refreshTimings() {
        timings = TranslationPreferences.translationTimings()
    }

    private func finishTiming(_ outcome: TranslationTiming.Outcome) {
        guard let timingStart else { return }
        self.timingStart = nil
        TranslationPreferences.recordTiming(.init(channel: .application, outcome: outcome,
                                                   startedAt: timingStart))
        refreshTimings()
    }

    private func timingStatus(_ outcome: TranslationTiming.Outcome) -> String {
        switch outcome {
        case .succeeded: return "Başarılı"
        case .failed: return "Hata"
        case .cancelled: return "İptal"
        }
    }

    private func shareCorrection() {
        guard let response, !sendingFeedback else { return }
        let correctionText = correction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !correctionText.isEmpty, correctionText != response.translation else { return }
        let sent = TranslationCorrection(from: response.sourceLanguage, to: Languages.code(target),
                                         source: input, translation: correctionText)
        sendingFeedback = true
        Task {
            defer { sendingFeedback = false }
            do {
                try await GulKeyService.submitFeedback(original: response.translation, correction: sent)
                guard input == sent.source, correction.trimmingCharacters(in: .whitespacesAndNewlines) == sent.translation,
                      Languages.code(target) == sent.to else { return }
                sharedFeedback = true
                status = "Düzeltme kalite incelemesine alındı."
            } catch {
                status = "Düzeltme gönderilemedi. Kişisel tercihini yine kaydedebilirsin."
            }
        }
    }

    private func saveCorrection() {
        guard let response else { return }
        let value = correction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf16.count <= 2400 else { return }
        let saved = TranslationPreferences.remember(.init(from: response.sourceLanguage, to: Languages.code(target),
                                                            source: input, translation: value))
        status = saved ? "Tercihin kaydedildi." : "Tercihin kaydedilemedi."
    }
}

private struct ClipboardShortcutSetupView: View {
    var body: some View {
        List {
            Section("Kestirmeler") {
                Text("Yeni bir kestirme oluştur ve adını GulKey ile Çevir koy.")
                Text("Panoyu Al eylemini ekle.")
                Text("GulKey ile Çevir eylemini ekle. Metin alanında Pano değişkenini kullan ve hedef dili seç.")
                Text("Uyarı Göster eylemini ekle. Mesaj alanında GulKey ile Çevir sonucunu kullan.")
                Link("Yeni kestirme oluştur", destination: URL(string: "shortcuts://create-shortcut")!)
            }
            Section("iPhone") {
                Text("Ayarlar → Erişilebilirlik → Dokunma → Arkaya Dokun → Çift Dokunma → GulKey ile Çevir")
                Text("Mesajı kopyala ve iPhone’un arkasına iki kez dokun. iOS pano erişimi isterse izin ver.")
            }
        }
        .navigationTitle("Arkaya Dokun")
    }
}
