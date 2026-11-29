import AppKit
import AVFoundation
import Foundation
import Speech
import UniformTypeIdentifiers
import Vision

/// macOS 语音听写与 OCR：识别结果统一送入 AI 侧栏，由用户选择后续动作。
public final class MacOSMultimodalController {
    private let configManager: ConfigManager
    private let sidebar = AISidebarController.shared

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var partialTranscript = ""

    public init(configManager: ConfigManager) {
        self.configManager = configManager
    }

    deinit {
        cleanupSpeech()
    }

    // MARK: - Speech

    public func startDictation() {
        Task { [weak self] in
            guard let self else { return }
            let configuration = await self.configManager.current()
            guard configuration.multimodal.enabled else {
                self.showMessage("多模态输入已在设置中关闭。")
                return
            }
            let speechStatus = SFSpeechRecognizer.authorizationStatus()
            if speechStatus == .notDetermined {
                await withCheckedContinuation { continuation in
                    SFSpeechRecognizer.requestAuthorization { _ in continuation.resume() }
                }
            }
            guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
                self.showMessage("语音识别未授权，请在系统设置中开启“语音识别”。")
                return
            }

            let microphoneGranted: Bool
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                microphoneGranted = await withCheckedContinuation { continuation in
                    AVCaptureDevice.requestAccess(for: .audio) { granted in continuation.resume(returning: granted) }
                }
            } else {
                microphoneGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            }
            guard microphoneGranted else {
                self.showMessage("麦克风未授权，请在系统设置中开启麦克风权限。")
                return
            }

            let identifier = configuration.multimodal.localeIdentifier ?? Locale.current.identifier
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier)), recognizer.isAvailable else {
                self.showMessage("当前语言不支持语音识别：\(identifier)")
                return
            }

            await MainActor.run {
                self.beginSpeech(
                    recognizer: recognizer,
                    configuration: configuration,
                    identifier: identifier
                )
            }
        }
    }

    public func stopDictation() {
        recognitionRequest?.endAudio()
        audioEngine?.stop()
        cleanupAudioTap()
    }

    private func beginSpeech(
        recognizer: SFSpeechRecognizer,
        configuration: InputConfiguration,
        identifier: String
    ) {
        cleanupSpeech()
        partialTranscript = ""

        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if configuration.multimodal.preferOnDeviceRecognition, recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            showMessage("无法启动麦克风：\(error.localizedDescription)")
            cleanupSpeech()
            return
        }

        audioEngine = engine
        recognitionRequest = request
        statusMessage("正在听写… 再次选择“停止听写”结束。")

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result {
                self.partialTranscript = result.bestTranscription.formattedString
                self.statusMessage("正在听写：\(String(self.partialTranscript.suffix(40)))")
                if result.isFinal {
                    let text = self.partialTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.cleanupSpeech()
                    if !text.isEmpty {
                        self.deliver(text: text, source: .speech, localeIdentifier: identifier)
                    }
                }
            }
            if error != nil {
                self.cleanupSpeech()
                self.showMessage("语音识别失败，请重试。")
            }
        }
    }

    private func cleanupSpeech() {
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        audioEngine?.stop()
        cleanupAudioTap()
        audioEngine = nil
    }

    private func cleanupAudioTap() {
        guard let engine = audioEngine else { return }
        let inputNode = engine.inputNode
        inputNode.removeTap(onBus: 0)
    }

    // MARK: - OCR

    public func recognizeClipboardImage() {
        Task { [weak self] in
            guard let self else { return }
            let configuration = await self.configManager.current()
            guard configuration.multimodal.enabled else {
                self.showMessage("多模态输入已在设置中关闭。")
                return
            }
            if configuration.privacy.clipboardProtection {
                self.showMessage("剪贴板保护已开启；请在确认后手动读取剪贴板图片。")
            }
            guard let image = NSPasteboard.general.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage else {
                self.showMessage("剪贴板中没有可识别的图片。")
                return
            }
            self.recognize(image: image, source: .clipboardImage, configuration: configuration)
        }
    }

    public func chooseImageFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if #available(macOS 13.0, *) {
            panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        } else {
            panel.allowedFileTypes = ["png", "jpg", "jpeg", "heic", "tiff"]
        }
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url, let image = NSImage(contentsOf: url) else { return }
            self?.configuration { configuration in
                self?.recognize(image: image, source: .imageFile, configuration: configuration)
            }
        }
    }

    public func captureScreenSelection() {
        configuration { [weak self] configuration in
            guard let self else { return }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-c"]
            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                self.showMessage("无法启动屏幕选区：\(error.localizedDescription)")
                return
            }
            guard process.terminationStatus == 0,
                  let image = NSPasteboard.general.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage else {
                self.showMessage("屏幕选区取消、失败或缺少屏幕录制权限。")
                return
            }
            self.recognize(image: image, source: .screenSelection, configuration: configuration)
        }
    }

    private func configuration(_ handler: @escaping (InputConfiguration) -> Void) {
        Task { [weak self] in
            guard let self else { return }
            let configuration = await self.configManager.current()
            guard configuration.multimodal.enabled else {
                self.showMessage("多模态输入已在设置中关闭。")
                return
            }
            handler(configuration)
        }
    }

    private func recognize(image: NSImage, source: RecognitionSource, configuration: InputConfiguration) {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            showMessage("图片格式无法识别。")
            return
        }
        let request = VNRecognizeTextRequest { [weak self] request, error in
            guard let self else { return }
            if error != nil {
                self.showMessage("OCR 识别失败，请重试。")
                return
            }
            let text = (request.results as? [VNRecognizedTextObservation] ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                self.showMessage("图片中没有识别到文字。")
                return
            }
            self.deliver(
                text: text,
                source: source,
                localeIdentifier: configuration.multimodal.localeIdentifier ?? Locale.current.identifier
            )
        }
        request.recognitionLevel = VNRequestTextRecognitionLevel.accurate
        request.usesLanguageCorrection = true
        let identifier = configuration.multimodal.localeIdentifier ?? Locale.current.identifier
        request.recognitionLanguages = [identifier]

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.showMessage("OCR 执行失败：\(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - Delivery

    private func deliver(text: String, source: RecognitionSource, localeIdentifier: String) {
        let result = RecognitionResult(
            text: text,
            source: source,
            localeIdentifier: localeIdentifier
        )
        Task { [weak self] in
            guard let self else { return }
            await EfficiencyStatsStore.shared.recordRecognition(source: source)
            let configuration = await self.configManager.current()
            if configuration.multimodal.showAIpanelAfterRecognition {
                await MainActor.run {
                    self.sidebar.presentRecognition(result)
                }
            } else {
                let inserted = MenuTextAccess.insert(
                    result.text,
                    into: MenuTextAccess.capture(),
                    replaceSelection: false,
                    allowClipboardFallback: !configuration.privacy.clipboardProtection
                )
                if !inserted {
                    MenuTextAccess.copy(result.text)
                    self.showMessage("已复制识别结果，请在目标应用中手动粘贴。")
                }
            }
        }
    }

    private func statusMessage(_ text: String) {
        sidebar.showStatus(text)
    }

    private func showMessage(_ text: String) {
        let alert = NSAlert()
        alert.messageText = "灵犀语音 / OCR"
        alert.informativeText = text
        alert.alertStyle = .informational
        alert.addButton(withTitle: "好")
        alert.runModal()
    }
}
