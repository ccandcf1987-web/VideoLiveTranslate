import Foundation
import Combine
import Speech

@MainActor
final class SubtitleModel: ObservableObject {
    @Published var originalText: String = ""
    @Published var translatedText: String = "等待字幕…先开启广播，再切到视频 App 播放。"
    @Published var isBroadcasting: Bool = false
    @Published var status: String = "未开始"

    // Settings (editable in UI)
    @Published var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: "baseURL") }
    }
    @Published var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: "apiKey") }
    }
    @Published var modelName: String {
        didSet { UserDefaults.standard.set(modelName, forKey: "modelName") }
    }
    @Published var speechLocale: String {
        didSet { SharedStore.speechLocale = speechLocale }
    }
    @Published var targetLanguage: String {
        didSet { UserDefaults.standard.set(targetLanguage, forKey: "targetLanguage") }
    }

    private var lastTranslatedSource: String = ""
    private var translateTask: Task<Void, Never>?
    private var pollTimer: Timer?

    init() {
        baseURL = UserDefaults.standard.string(forKey: "baseURL") ?? "https://blockrun.ai/api/v1"
        apiKey = UserDefaults.standard.string(forKey: "apiKey") ?? "free"
        modelName = UserDefaults.standard.string(forKey: "modelName") ?? "stepfun/step-5-preview"
        speechLocale = SharedStore.speechLocale
        targetLanguage = UserDefaults.standard.string(forKey: "targetLanguage") ?? "简体中文"
        observeDarwin()
        // Polling fallback: Darwin notifications can be coalesced/lost.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshFromShared() }
        }
    }

    func requestSpeechAuthorization() {
        SFSpeechRecognizer.requestAuthorization { [weak self] auth in
            Task { @MainActor in
                self?.status = (auth == .authorized) ? "语音识别已授权" : "语音识别未授权，请到设置里打开"
            }
        }
    }

    private func observeDarwin() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            center, observer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                let model = Unmanaged<SubtitleModel>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in model.refreshFromShared() }
            },
            SharedStore.notificationName as CFString, nil, .deliverImmediately
        )
    }

    func refreshFromShared() {
        isBroadcasting = SharedStore.isBroadcasting
        let text = SharedStore.recognizedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != originalText else { return }
        originalText = text
        scheduleTranslate(text)
    }

    private func scheduleTranslate(_ text: String) {
        // Only translate when the sentence grew meaningfully or ended.
        let ended = text.hasSuffix(".") || text.hasSuffix("。") || text.hasSuffix("?") || text.hasSuffix("!")
        guard ended || abs(text.count - lastTranslatedSource.count) > 12 else { return }
        translateTask?.cancel()
        translateTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.translate(text)
        }
    }

    private func translate(_ text: String) async {
        lastTranslatedSource = text
        let endpoint = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/chat/completions"
        guard let url = URL(string: endpoint) else { status = "接口地址无效"; return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 20
        let body: [String: Any] = [
            "model": modelName,
            "messages": [
                ["role": "system", "content": "你是实时字幕翻译。把用户给的台词翻译成\(targetLanguage)，只输出译文，不要解释，不要加引号。"],
                ["role": "user", "content": text]
            ],
            "temperature": 0.2
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                status = "翻译接口返回 \(http.statusCode)，稍后自动重试"
                return
            }
            struct Resp: Decodable {
                struct Choice: Decodable {
                    struct Message: Decodable { let content: String? }
                    let message: Message
                }
                let choices: [Choice]
            }
            if let decoded = try? JSONDecoder().decode(Resp.self, from: data),
               let content = decoded.choices.first?.message.content?
                .trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty {
                translatedText = content
                status = "翻译中"
                PiPManager.shared.update(original: originalText, translated: content)
            }
        } catch {
            status = "翻译请求失败：\(error.localizedDescription)"
        }
    }
}
