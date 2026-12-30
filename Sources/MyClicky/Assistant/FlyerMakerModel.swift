import AppKit
import Foundation

@MainActor
final class FlyerMakerModel: ObservableObject {
    static let maxComics = 8

    @Published var show: FlyerShow { didSet { if show != oldValue { changed() } } }
    @Published var comics: [FlyerComic] { didSet { if comics != oldValue { changed() } } }
    @Published private(set) var images: [UUID: CGImage] = [:]
    @Published private(set) var busy: Set<UUID> = []
    @Published private(set) var preview: CGImage?
    @Published var notice: String?
    @Published private(set) var savedMark: FlyerSavedMark?

    let folder: URL
    private var sharpen: Task<Void, Never>?

    init(folder: URL = FlyerMakerStore.defaultFolder) {
        self.folder = folder
        let document = FlyerMakerStore.load(from: folder) ?? FlyerMakerDocument(show: FlyerShow(), comics: [])
        show = document.show
        comics = document.comics
        savedMark = FlyerMakerStore.loadSavedMark(from: folder)
        for comic in comics {
            if let cutout = comic.cutout {
                let cutoutURL = FlyerMakerStore.cutoutURL(named: cutout, in: folder)
                if let image = FlyerMakerStore.loadImage(at: cutoutURL) {
                    images[comic.id] = image
                } else {
                    let photoURL = FlyerMakerStore.photoURL(named: comic.photo, in: folder)
                    if let image = FlyerMakerStore.loadImage(at: photoURL) {
                        images[comic.id] = image
                    }
                }
            } else {
                let photoURL = FlyerMakerStore.photoURL(named: comic.photo, in: folder)
                if let image = FlyerMakerStore.loadImage(at: photoURL) {
                    images[comic.id] = image
                }
            }
        }
        refreshPreview()
        for comic in comics where comic.cutout == nil && !comic.usedOriginalPhoto {
            processCutout(for: comic.id)
        }
    }

    var document: FlyerMakerDocument {
        FlyerMakerDocument(show: show, comics: comics)
    }

    var savedFileURL: URL? {
        savedMark.map { URL(fileURLWithPath: $0.path) }
    }

    var hasUnsavedChanges: Bool {
        guard let savedMark else { return true }
        guard FileManager.default.fileExists(atPath: savedMark.path) else { return true }
        return FlyerMakerStore.fingerprint(document) != FlyerMakerStore.fingerprint(savedMark.document)
    }

    func markSaved(_ document: FlyerMakerDocument, to url: URL) {
        savedMark = FlyerSavedMark(document: document, path: url.path)
        FlyerMakerStore.writeSavedMark(savedMark!, to: folder)
    }

    func addComic(photoURL: URL) {
        if comics.count >= FlyerMakerModel.maxComics {
            notice = "A flyer can have up to 8 comics."
            return
        }
        let id = UUID()
        guard let photo = FlyerMakerStore.importPhoto(from: photoURL, id: id, into: folder),
              let image = FlyerMakerStore.loadImage(at: FlyerMakerStore.photoURL(named: photo, in: folder)) else {
            notice = "Couldn't read \(photoURL.lastPathComponent)."
            return
        }
        let info = FlyerCutoutInfo.faceFallback(w: Double(image.width), h: Double(image.height))
        images[id] = image
        comics.append(FlyerComic(id: id, name: "COMIC #\(comics.count + 1)", photo: photo, info: info))
        notice = nil
        processCutout(for: id)
    }

    func removeComic(id: UUID) {
        guard let index = comics.firstIndex(where: { $0.id == id }) else { return }
        let comic = comics[index]
        busy.remove(id)
        images.removeValue(forKey: id)
        comics.remove(at: index)
        FlyerMakerStore.removeFiles(for: comic, in: folder)
        notice = nil
    }

    func moveComic(id: UUID, by delta: Int) {
        guard let index = comics.firstIndex(where: { $0.id == id }) else { return }
        let target = index + delta
        guard comics.indices.contains(target) else { return }
        comics.swapAt(index, target)
    }

    func processCutout(for id: UUID) {
        guard let index = comics.firstIndex(where: { $0.id == id }) else { return }
        let photoURL = FlyerMakerStore.photoURL(named: comics[index].photo, in: folder)
        busy.insert(id)
        Task.detached(priority: .userInitiated) { [weak self] in
            let outcome = FlyerCutout.run(photoURL: photoURL)
            await MainActor.run {
                self?.finishCutout(id: id, outcome: outcome)
            }
        }
    }

    func fullSizeImage() -> CGImage? {
        FlyerRenderer.render(show: show, comics: comics, images: images)
    }

    func exportPNGData() -> Data? {
        guard let image = fullSizeImage() else { return nil }
        return FlyerRenderer.pngData(for: image)
    }

    func exportPNG(to url: URL) -> Bool {
        guard let image = fullSizeImage() else { return false }
        return FlyerRenderer.writePNG(image, to: url)
    }

    func captureExport() -> (NSImage, URL)? {
        guard let image = fullSizeImage() else { return nil }
        let exportFolder = folder.appendingPathComponent("export", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: exportFolder, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        let url = exportFolder.appendingPathComponent("flyer.png")
        guard FlyerRenderer.writePNG(image, to: url) else { return nil }
        let nsImage = NSImage(cgImage: image, size: NSSize(width: 1080, height: 1350))
        return (nsImage, url)
    }

    private func changed() {
        FlyerMakerStore.save(FlyerMakerDocument(show: show, comics: comics), to: folder)
        refreshPreview()
    }

    private func refreshPreview() {
        // Half size keeps typing and dragging quick; full size follows once things settle.
        preview = FlyerRenderer.render(show: show, comics: comics, images: images, scale: 0.5)
        sharpen?.cancel()
        sharpen = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            self.preview = self.fullSizeImage()
        }
    }

    private func finishCutout(id: UUID, outcome: FlyerCutout.Outcome?) {
        busy.remove(id)
        guard let index = comics.firstIndex(where: { $0.id == id }) else { return }
        guard let outcome else {
            notice = "Couldn't read that photo."
            return
        }
        if outcome.foundPerson {
            if let cutout = FlyerMakerStore.writeCutout(outcome.image, id: id, into: folder) {
                images[id] = outcome.image
                comics[index].cutout = cutout
                comics[index].info = outcome.info
                comics[index].usedOriginalPhoto = false
                notice = outcome.foundFace ? nil : "No face found in \(comics[index].name) — using the default face box."
            } else {
                notice = "Couldn't save the cutout for \(comics[index].name)."
            }
        } else {
            images[id] = outcome.image
            comics[index].cutout = nil
            comics[index].info = outcome.info
            comics[index].usedOriginalPhoto = true
            notice = "No person found in \(comics[index].name) — using the original photo."
        }
    }
}
