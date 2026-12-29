import AppKit

extension AssistantController {
    func wireCaptureFeatures() {
        panel.state.captureHistory = CaptureHistoryStore.load()

        let existingItems = panel.state.captureHistory.prefix(AssistantState.maxCaptureTray).reversed()
        for entry in existingItems {
            guard FileManager.default.fileExists(atPath: entry.filePath) else { continue }
            
            let img: NSImage
            if entry.attachmentKind == .file {
                let icon = NSWorkspace.shared.icon(forFile: entry.filePath)
                icon.size = NSSize(width: 256, height: 256)
                img = icon
            } else {
                guard let loadedImg = NSImage(contentsOfFile: entry.filePath), loadedImg.isValid else { continue }
                img = loadedImg
            }
            
            panel.state.captureTray.append(AssistantState.CaptureTrayItem(image: img, url: entry.url, kind: entry.attachmentKind))
        }

        if panel.state.captureImage == nil, let newest = panel.state.captureTray.last {
            panel.state.captureTraySelection = newest.id
            panel.state.attachmentKind = newest.kind
            panel.state.captureImage = newest.image
            panel.state.captureURL = newest.url
        }

        panel.state.onCopyCaptureText = { [weak self] in
            self?.copyCaptureTextToClipboard()
        }
        panel.state.onAskAboutCapture = { [weak self] in
            self?.askPeekyAboutCurrentCapture()
        }
        panel.state.onPasteCaptureToClaude = { [weak self] in
            self?.pasteCurrentCaptureToClaude()
        }
        panel.state.onTriggerRegionCapture = { [weak self] in
            self?.panel.hide()
            self?.onCaptureRequest?()
        }
        panel.state.onTriggerWindowCapture = { [weak self] in
            self?.panel.hide()
            self?.onWindowCaptureRequest?()
        }
        panel.state.onTriggerTimedCapture = { [weak self] seconds in
            self?.panel.hide()
            self?.onTimedCaptureRequest?(seconds)
        }
        panel.state.onOpenCaptureHistory = { [weak self] entry in
            self?.openCaptureHistoryEntry(entry)
        }
        panel.state.onDeleteCaptureHistory = { [weak self] entry in
            self?.deleteCaptureHistoryEntry(entry)
        }
        panel.state.onClearCaptureHistory = { [weak self] in
            self?.clearCaptureHistory()
        }
    }

    func handleCaptureCancelled() {
        showPanel()
    }

    func handleCaptureFailed(_ message: String) {
        showPanel()
        hud.report(message, ok: false)
    }

    func recordCaptureInHistory(url: URL, kind: AssistantState.AttachmentKind, image: NSImage) {
        let existingOCR = panel.state.captureHistory.first(where: { $0.filePath == url.path })?.ocrText ?? ""
        
        let entry = CaptureHistoryEntry(
            filePath: url.path,
            fileName: url.lastPathComponent,
            kind: kind,
            date: Date(),
            ocrText: existingOCR
        )
        
        CaptureHistoryStore.upsert(entry, into: &panel.state.captureHistory)
        CaptureHistoryStore.save(panel.state.captureHistory)
        
        if kind != .file && existingOCR.isEmpty {
            let path = url.path
            let generation = panel.state.captureOCRTracker.begin(for: path)
            Task {
                let recognized = await CaptureTextOCR.recognizeText(in: image)
                _ = CaptureHistoryStore.applyOCRResult(
                    recognized,
                    for: path,
                    generation: generation,
                    tracker: self.panel.state.captureOCRTracker,
                    in: &self.panel.state.captureHistory
                )
            }
        }
    }

    func refreshCaptureHistoryOCR(for url: URL, image: NSImage) {
        let path = url.path
        let generation = panel.state.captureOCRTracker.begin(for: path)
        CaptureHistoryStore.updateOCR("", for: path, in: &panel.state.captureHistory)
        Task {
            let recognized = await CaptureTextOCR.recognizeText(in: image)
            _ = CaptureHistoryStore.applyOCRResult(
                recognized,
                for: path,
                generation: generation,
                tracker: self.panel.state.captureOCRTracker,
                in: &self.panel.state.captureHistory
            )
        }
    }

    func renameCaptureInHistory(from oldURL: URL, to newURL: URL) {
        if let idx = panel.state.captureHistory.firstIndex(where: { $0.filePath == oldURL.path }) {
            panel.state.captureHistory[idx].filePath = newURL.path
            panel.state.captureHistory[idx].fileName = newURL.lastPathComponent
            CaptureHistoryStore.save(panel.state.captureHistory)
        }
    }

    private func copyCaptureTextToClipboard() {
        guard let image = panel.state.imageForClipboard else { return }
        panel.state.captureOCRBusy = true
        // Copy only, never stored in history: this image may be the unredacted original.

        Task {
            defer { self.panel.state.captureOCRBusy = false }
            let text = await CaptureTextOCR.recognizeText(in: image)

            if text.isEmpty {
                hud.report("No text found in capture.", ok: false)
                return
            }

            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)

            hud.report("Copied text from capture.", ok: true)
            toast.show("Copied capture text")
        }
    }

    private func askPeekyAboutCurrentCapture() {
        guard let image = panel.state.imageForClipboard else { return }
        let name = panel.state.captureURL?.lastPathComponent ?? "capture.png"
        addAskAttachments([(image, name)], via: "capture-tab")
        hud.report("Capture attached — ask Peeky below.", ok: true)
    }

    private func pasteCurrentCaptureToClaude() {
        _ = copyPairToClipboard()
        Task {
            let result = await ClaudeDesktopPaste.run(send: false)
            self.hud.report(result.message, ok: result.ok)
            if result.ok {
                self.toast.show("Pasted capture to Claude")
            }
        }
    }

    private func openCaptureHistoryEntry(_ entry: CaptureHistoryEntry) {
        guard FileManager.default.fileExists(atPath: entry.filePath) else {
            hud.report("File not found: \(entry.fileName)", ok: false)
            return
        }
        
        let img: NSImage
        if entry.attachmentKind == .file {
            let icon = NSWorkspace.shared.icon(forFile: entry.filePath)
            icon.size = NSSize(width: 256, height: 256)
            img = icon
        } else {
            guard let loadedImg = NSImage(contentsOfFile: entry.filePath), loadedImg.isValid else {
                hud.report("Could not open \(entry.fileName)", ok: false)
                return
            }
            img = loadedImg
        }
        
        panel.state.showingCaptureHistory = false
        
        if let existing = panel.state.captureTray.first(where: { $0.url.path == entry.filePath }) {
            selectCaptureItem(existing.id)
        } else {
            showCapture(image: img, url: entry.url, kind: entry.attachmentKind)
        }
    }

    private func deleteCaptureHistoryEntry(_ entry: CaptureHistoryEntry) {
        panel.state.captureHistory.removeAll { $0.id == entry.id }
        CaptureHistoryStore.save(panel.state.captureHistory)
    }

    private func clearCaptureHistory() {
        panel.state.captureHistory = []
        CaptureHistoryStore.save([])
    }
}
