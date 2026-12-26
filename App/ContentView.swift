import SwiftUI
import ReplayKit

struct ContentView: View {
    @EnvironmentObject var model: SubtitleModel
    @State private var pipOn = false

    private let locales: [(String, String)] = [
        ("en-US", "英语"), ("ja-JP", "日语"), ("ko-KR", "韩语"),
        ("zh-CN", "中文"), ("fr-FR", "法语"), ("de-DE", "德语"), ("es-ES", "西班牙语")
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("字幕") {
                    Text(model.translatedText)
                        .font(.title3.bold())
                    if !model.originalText.isEmpty {
                        Text(model.originalText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Circle()
                            .fill(model.isBroadcasting ? Color.green : Color.gray)
                            .frame(width: 10, height: 10)
                        Text(model.isBroadcasting ? "广播中（正在抓 App 内声音）" : "未广播")
                        Spacer()
                        Text(model.status).font(.footnote).foregroundStyle(.secondary)
                    }
                    Text(SharedStore.hasSharedContainer
                         ? "共享区已连接：\(SharedStore.appGroup)"
                         : "共享区未连接（扩展文字传不过来）：请用 SideStore 真装并保留扩展，不要装进 LiveContainer")
                        .font(.footnote)
                        .foregroundStyle(SharedStore.hasSharedContainer ? Color.secondary : Color.red)
                }

                Section("开始") {
                    // System broadcast picker: long-press / tap, choose this app, Start Broadcast.
                    BroadcastPickerView()
                        .frame(height: 52)
                    Text("点上面按钮 → 选「视频实时翻译」→ 开始广播。然后切到视频 App 播放（不用外放，戴耳机也行），字幕会出现在画中画小窗。")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(pipOn ? "关闭画中画字幕" : "开启画中画字幕") {
                        if pipOn { PiPManager.shared.stop() } else {
                            PiPManager.shared.update(original: model.originalText,
                                                     translated: model.translatedText)
                            PiPManager.shared.start()
                        }
                        pipOn.toggle()
                    }
                    if !PiPManager.shared.isSupported {
                        Text("此设备不支持画中画").font(.footnote).foregroundStyle(.red)
                    }
                }

                Section("语言") {
                    Picker("视频语言（识别）", selection: $model.speechLocale) {
                        ForEach(locales, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    TextField("译文语言", text: $model.targetLanguage)
                }

                Section("翻译接口（OpenAI 兼容）") {
                    TextField("Base URL", text: $model.baseURL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("API Key", text: $model.apiKey)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("模型", text: $model.modelName)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
            }
            .navigationTitle("视频实时翻译")
            .onAppear { model.requestSpeechAuthorization() }
        }
    }
}

/// Wraps RPSystemBroadcastPickerView pointing at our broadcast extension.
struct BroadcastPickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 60, height: 52))
        picker.preferredExtension = "com.king.videolivetranslate.broadcast"
        picker.showsMicrophoneButton = false
        return picker
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
