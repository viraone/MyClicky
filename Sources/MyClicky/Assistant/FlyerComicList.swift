import CoreGraphics
import SwiftUI

/// The "Comics" half of the Flyer Maker: one card per comic and an add tile.
struct FlyerComicList: View {
    @ObservedObject var model: FlyerMakerModel
    let accent: Color
    let onAddPhotos: () -> Void
    @State private var adjusting: UUID?

    var body: some View {
        VStack(spacing: 8) {
            ForEach($model.comics) { $comic in
                card($comic)
            }
            if model.comics.count < FlyerMakerModel.maxComics { addTile }
        }
    }

    private var addTile: some View {
        Button(action: onAddPhotos) {
            VStack(spacing: 5) {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(accent)
                Text(model.comics.isEmpty ? "Add your comics" : "Add a comic")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Text("Drop photos here or click to choose")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .frame(maxWidth: .infinity, minHeight: model.comics.isEmpty ? 150 : 76)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(accent.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [6, 5])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func card(_ binding: Binding<FlyerComic>) -> some View {
        let comic = binding.wrappedValue
        let index = model.comics.firstIndex { $0.id == comic.id } ?? 0
        // The ring matches this comic's card colour on the flyer.
        let color = Color(cgColor: FlyerRenderer.cardColors[index % FlyerRenderer.cardColors.count])
        let open = adjusting == comic.id
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                thumbnail(comic, color: color)
                VStack(alignment: .leading, spacing: 2) {
                    TextField("Comic \(index + 1)'s name", text: nameBinding(binding.name))
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(status(comic))
                        .font(.system(size: 10.5))
                        .foregroundStyle(comic.usedOriginalPhoto ? Color.orange : .white.opacity(0.4))
                        .lineLimit(1)
                }
                iconButton("slider.horizontal.3", help: "Adjust the photo", tint: open ? accent : nil) {
                    adjusting = open ? nil : comic.id
                }
                VStack(spacing: 2) {
                    arrowButton("chevron.up", help: "Move up", disabled: index == 0) {
                        model.moveComic(id: comic.id, by: -1)
                    }
                    arrowButton("chevron.down", help: "Move down", disabled: index == model.comics.count - 1) {
                        model.moveComic(id: comic.id, by: 1)
                    }
                }
                iconButton("trash", help: "Remove this comic", tint: nil) { model.removeComic(id: comic.id) }
            }
            if open {
                slider("Size", value: binding.zoom, range: 0.5...2.5)
                slider("Height", value: binding.lift, range: -150...300)
                Button("Reset photo") {
                    binding.wrappedValue.zoom = 1
                    binding.wrappedValue.lift = 0
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accent)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(open ? 0.08 : 0.045)))
        .animation(.easeOut(duration: 0.18), value: open)
    }

    private func status(_ comic: FlyerComic) -> String {
        if model.busy.contains(comic.id) { return "Cutting out the photo…" }
        if comic.usedOriginalPhoto { return "No person found, showing the whole photo" }
        return Self.isPlaceholder(comic.name) ? "Type a name" : "On the flyer"
    }

    /// A new comic is called "COMIC #n". The field shows that as an empty
    /// prompt, so typing a name doesn't start with deleting the placeholder.
    static func isPlaceholder(_ name: String) -> Bool {
        name.range(of: #"^COMIC #\d+$"#, options: .regularExpression) != nil
    }

    private func nameBinding(_ name: Binding<String>) -> Binding<String> {
        Binding(
            get: { Self.isPlaceholder(name.wrappedValue) ? "" : name.wrappedValue },
            set: { value in
                if value.isEmpty && Self.isPlaceholder(name.wrappedValue) { return }
                name.wrappedValue = value
            })
    }

    /// A square around the face, in the cutout's top-down pixels.
    static func faceCrop(_ info: FlyerCutoutInfo) -> CGRect {
        let side = max(1, min(info.fw * 1.7, info.w, info.h))
        let x = min(max(0, info.fx - side / 2), info.w - side)
        let y = min(max(0, info.fy - side / 2), info.h - side)
        return CGRect(x: x, y: y, width: side, height: side)
    }

    private func thumbnail(_ comic: FlyerComic, color: Color) -> some View {
        let image = model.images[comic.id].map { full in
            comic.info.flatMap { full.cropping(to: Self.faceCrop($0)) } ?? full
        }
        return ZStack {
            Circle().fill(color)
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            }
            if model.busy.contains(comic.id) { ProgressView().controlSize(.small) }
        }
        .frame(width: 48, height: 48)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(color, lineWidth: 2.5))
    }

    private func iconButton(_ icon: String, help: String, tint: Color?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint ?? .white.opacity(0.6))
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func arrowButton(_ icon: String, help: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white.opacity(disabled ? 0.15 : 0.6))
                .frame(width: 24, height: 15)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 44, alignment: .leading)
            Slider(value: value, in: range)
                .controlSize(.small)
                .tint(accent)
        }
    }
}
