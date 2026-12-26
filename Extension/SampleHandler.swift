import ReplayKit
import Speech
import AVFoundation

/// Broadcast Upload Extension: receives in-app audio (.audioApp)
/// without speaker playback, runs speech recognition, and writes
/// recognized text to the App Group for the main app to translate.
@objc(SampleHandler)
final class SampleHandler: RPBroadcastSampleHandler {

    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var startedAt = Date()
    private var lastText = ""

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        SharedStore.isBroadcasting = true
        startRecognition()
    }

    override func broadcastPaused() {}

    override func broadcastResumed() {
        if request == nil { startRecognition() }
    }

    override func broadcastFinished() {
        SharedStore.isBroadcasting = false
        stopRecognition()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer,
                                      with sampleBufferType: RPSampleBufferType) {
        // Only in-app audio; ignore video frames and microphone.
        guard sampleBufferType == .audioApp else { return }
        guard let request else { return }
        // SFSpeechRecognizer tasks are time-limited (~1 min); rotate.
        if Date().timeIntervalSince(startedAt) > 50 {
            restartRecognition()
            return
        }
        if let pcm = makePCMBuffer(from: sampleBuffer) {
            request.append(pcm)
        }
    }

    // MARK: - Speech recognition

    private func startRecognition() {
        let locale = Locale(identifier: SharedStore.speechLocale)
        recognizer = SFSpeechRecognizer(locale: locale)
        guard let recognizer, recognizer.isAvailable else { return }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // On-device when supported: lower latency, works offline.
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.request = request
        startedAt = Date()

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result {
                let text = result.bestTranscription.formattedString
                if !text.isEmpty, text != self.lastText {
                    self.lastText = text
                    SharedStore.recognizedText = text
                }
                if result.isFinal {
                    self.restartRecognition()
                    return
                }
            }
            if error != nil {
                self.restartRecognition()
            }
        }
    }

    private func restartRecognition() {
        stopRecognition()
        startRecognition()
    }

    private func stopRecognition() {
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        lastText = ""
    }

    // MARK: - CMSampleBuffer -> AVAudioPCMBuffer

    private func makePCMBuffer(from sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)?.pointee
        else { return nil }

        var asbdCopy = asbd
        guard let format = AVAudioFormat(streamDescription: &asbdCopy) else { return nil }
        let frameCount = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        guard frameCount > 0,
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
        else { return nil }
        pcm.frameLength = frameCount

        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return nil }
        var lengthAtOffset = 0
        var totalLength = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        let status = CMBlockBufferGetDataPointer(blockBuffer, atOffset: 0,
                                                 lengthAtOffsetOut: &lengthAtOffset,
                                                 totalLengthOut: &totalLength,
                                                 dataPointerOut: &dataPointer)
        guard status == kCMBlockBufferNoErr, let dataPointer else { return nil }

        // Broadcast audio is interleaved; deinterleave into channel buffers.
        let channels = Int(format.channelCount)
        let bytesPerFrame = Int(asbd.mBytesPerFrame)
        guard bytesPerFrame > 0, channels > 0 else { return nil }
        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        let isInt16 = !isFloat && asbd.mBitsPerChannel == 16

        for channel in 0..<channels {
            guard let channelData = pcm.floatChannelData?[channel] else { continue }
            for frame in 0..<Int(frameCount) {
                let offset = frame * bytesPerFrame + channel * (bytesPerFrame / channels)
                guard offset + 4 <= totalLength else { break }
                if isFloat {
                    var value: Float = 0
                    memcpy(&value, dataPointer.advanced(by: offset), 4)
                    channelData[frame] = value
                } else if isInt16 {
                    var value: Int16 = 0
                    memcpy(&value, dataPointer.advanced(by: offset), 2)
                    channelData[frame] = Float(value) / 32768.0
                }
            }
        }
        return pcm
    }
}
