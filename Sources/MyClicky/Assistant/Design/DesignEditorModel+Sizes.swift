import Foundation
import CoreGraphics

extension DesignEditorModel {
    /// Saves square, portrait and story copies of this design (not the size it already is), laid out again
    /// for each. With a folder, also writes this design and every copy there as PNG. Returns the number of copies.
    @discardableResult
    func makeEverySize(exportingTo folder: URL?) -> Int {
        saveNow()
        let original = document
        let presets = [DesignSizePreset.instagramPost, .instagramPortrait, .story].filter { $0.size != original.size }
        var copies: [DesignDocument] = []
        for preset in presets {
            let copy = DesignReflow.document(original, for: preset)
            try? FileManager.default.createDirectory(at: DesignStore.projectFolder(copy.id, root: root), withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: DesignStore.assetsFolder(original.id, root: root), to: DesignStore.assetsFolder(copy.id, root: root))
            if DesignStore.save(copy, root: root) { copies.append(copy) }
        }
        var written = 0
        if let folder {
            for doc in [original] + copies {
                let safe = doc.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
                let url = folder.appendingPathComponent("\(safe) \(Int(doc.width))x\(Int(doc.height)).png")
                let id = doc.id
                let projectRoot = root
                if DesignExport.export(doc, pageIndex: 0, format: .png, transparent: false, to: url, loader: { DesignStore.loadImage(file: $0, project: id, root: projectRoot) }) {
                    written += 1
                }
            }
        }
        saveNow() // keeps this design the most recently used one
        notice = folder == nil
            ? "Made \(copies.count) more sizes. Find them under Open."
            : "Made \(copies.count) more sizes and saved \(written) pictures. Find the designs under Open."
        return copies.count
    }
}
