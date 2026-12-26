# 视频实时翻译 VideoLiveTranslate

iOS 端视频实时字幕翻译：**抓 App 内声音，不用外放**，戴耳机也能用。

## 原理

- **ReplayKit Broadcast Upload Extension**（`RPBroadcastSampleHandler`）接收系统广播的 `.audioApp` 样本——这是其他 App 正在播放的声音，不经过扬声器。
- 扩展内用 `SFSpeechRecognizer` 做语音识别（默认 en-US，可选日/韩/中/法/德/西；支持时用设备端识别）。
- 识别文字经 **App Group**（`group.com.king.videolivetranslate`，UserDefaults suite + Darwin 通知）传给主 App。
- 主 App 调 OpenAI 兼容接口翻译（默认 `https://blockrun.ai/api/v1`，Key `free`，模型 `stepfun/step-5-preview`，设置里可改）。
- 译文显示在主 App，并渲染进 **画中画（PiP）悬浮小窗**，切到视频 App 也能看。

## 用法

1. LiveContainer 导入未签名 IPA 签名安装。
2. 打开 App，允许语音识别；确认视频语言、翻译接口。
3. 点「开启画中画字幕」，再点广播按钮 → 选「视频实时翻译」→ 开始广播。
   （也可以从控制中心长按录屏按钮，选择本 App 开始广播。）
4. 切到视频 App 播放。字幕出现在画中画小窗，可拖动/缩放。
5. 停止：在控制中心或状态栏停止广播。

## 构建

GitHub Actions（macos-26）：装 XcodeGen → 生成工程 → `xcodebuild` 未签名构建 → 打包 IPA → 上传 artifact。推到 GitHub 后手动或 push 触发 `build-ipa` workflow，下载 `VideoLiveTranslate-unsigned-ipa`。

本地：`brew install xcodegen && xcodegen generate && open VideoLiveTranslate.xcodeproj`

- Bundle ID：`com.king.videolivetranslate`，扩展 `com.king.videolivetranslate.broadcast`
- 最低 iOS 17，无第三方依赖。

## 已知风险

- **App Group 与侧载签名**：免费账号/LiveContainer 签名时 App Groups 能力可能被剥离或需要对应 provisioning；若共享容器不可用，扩展与主 App 传不了文字（字幕不动）。这是本方案最大不确定点，需真机验证。
- **扩展内存上限约 50MB**：语音识别放在扩展进程里，长时间运行可能被系统杀；代码已做约 50 秒轮换识别任务，但仍需真机长测。
- **语音识别授权**：主 App 先授权；扩展进程的授权状态在侧载环境下未验证。
- **DRM/受保护内容**：部分视频 App（流媒体 DRM）会禁止录屏/广播，`.audioApp` 可能无声或黑屏，这是系统限制。
- **PiP 渲染**：用 `AVSampleBufferDisplayLayer` 自绘字幕帧，1 秒一帧保活；个别系统版本 PiP 可能因无真实播放而暂停，需真机确认。
- **免费翻译接口**：BlockRun 免费模型可能 429 限流，设置里可换接口/Key/模型。
- 识别延迟约 1–3 秒，翻译再加网络延迟，字幕会比画面慢几秒。
