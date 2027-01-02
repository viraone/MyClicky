import Foundation

enum DesignChatPlan {
    struct Picture {
        let file: String
        let size: CGSize
    }

    /// System prompt describing the design assistant protocol.
    static let systemPrompt: String = """
    You are the design assistant inside Peeky's Design editor. You get the current page as JSON and a picture of it, then the user's request. Change the page by returning actions.

    Reply with ONLY one JSON object: {"reply": "one or two short plain sentences", "actions": [ ... ]}
    Use "actions": [] when the user only asks a question or wants advice.

    Coordinates are page pixels from the top left. x and y are the top-left corner of a box. Elements are listed back to front. "selected": true marks what the user has selected; "this" means that. Locked elements cannot be changed.

    Actions:
    {"type":"update","id":"...", plus any of: x, y, width, height, rotation, opacity (0-1), text, fontSize, font, bold, italic, textColor, align ("left","center","right"), fill, stroke, strokeWidth, cornerRadius, shadow}
    {"type":"add_text","text":"...", plus any of the fields above}
    {"type":"add_shape","shape":"rectangle"|"ellipse"|"triangle"|"star"|"hexagon"|"line"|"arrow", plus any of the fields above}
    {"type":"add_image","attachment":1, plus any of: x, y, width, height} puts an attached picture on the page; without x and y it fills the first empty photo box if there is one
    {"type":"update","id":"...","attachment":1} swaps the photo in an image layer for an attached picture
    A layer with "emptyPhotoBox": true is waiting for its picture: fill it with update and "attachment".
    {"type":"add_card","name":"...","attachment":1 (give it whenever a picture is attached for this card)} adds one more card to a grid of matching cards, for example another performer, and re-arranges the whole grid. ALWAYS use this for that: never build a card out of shapes and never move the other cards yourself. Only a name is needed; without a picture the card gets an empty photo box. Never invent a name or use a placeholder: if no name was given, ask for it and return no actions.
    {"type":"swap_cards","first":"NAME","second":"NAME"} makes two whole cards trade places (background, photo and name together). NAME is the words on that card. ALWAYS use this to swap cards or to move a card or performer to another's spot: never move a card's layers one by one.
    {"type":"delete","id":"..."}
    {"type":"front","id":"..."} or {"type":"back","id":"..."}
    {"type":"background","color":"#RRGGBB"} and optionally "color2":"#RRGGBB" and "angle" for a gradient

    Colours are "#RRGGBB"; fill may also be "none". A text box must be big enough for its words: about fontSize x 1.25 tall for each line. Keep everything inside the page. Change only what was asked.
    """

    /// The model often forgets to name the picture: a new card with no "attachment" takes the next attached picture nothing else uses.
    static func assigningAttachments(_ actions: [[String: Any]], count: Int) -> [[String: Any]] {
        guard count > 0 else { return actions }
        func attachmentNumber(_ action: [String: Any]) -> Int? {
            let value: Int?
            if let n = (action["attachment"] as? NSNumber)?.intValue {
                value = n
            } else if let s = action["attachment"] as? String {
                value = Int(s.trimmingCharacters(in: .whitespaces))
            } else {
                value = nil
            }
            guard let n = value, (1...count).contains(n) else { return nil }
            return n
        }
        var result = actions
        var used = Set<Int>()
        for i in result.indices {
            if let n = attachmentNumber(result[i]) {
                result[i]["attachment"] = n
                used.insert(n)
            }
        }
        for i in result.indices {
            let type = (result[i]["type"] as? String)?.lowercased()
            if type == "add_card", attachmentNumber(result[i]) == nil {
                if let n = (1...count).first(where: { !used.contains($0) }) {
                    result[i]["attachment"] = n
                    used.insert(n)
                }
            }
        }
        return result
    }

    /// First 8 characters of a UUID, lowercased.
    static func shortID(_ id: UUID) -> String {
        String(id.uuidString.lowercased().prefix(8))
    }

    /// JSON description of one page for the assistant.
    static func describe(_ document: DesignDocument, pageIndex: Int, selection: Set<UUID>) -> String {
        let count = max(1, document.pages.count)
        let index = min(max(0, pageIndex), count - 1)
        let page = document.pages[index]
        var elements: [[String: Any]] = []
        for element in page.elements {
            var item: [String: Any] = [
                "id": shortID(element.id),
                "kind": element.kind.rawValue,
                "x": Int(element.x.rounded()),
                "y": Int(element.y.rounded()),
                "width": Int(element.width.rounded()),
                "height": Int(element.height.rounded())
            ]
            if element.rotation != 0 { item["rotation"] = Int(element.rotation.rounded()) }
            if element.opacity < 1 { item["opacity"] = element.opacity }
            if element.locked { item["locked"] = true }
            if selection.contains(element.id) { item["selected"] = true }
            if element.kind == .text {
                item["text"] = element.text.string
                item["fontSize"] = Int(element.text.size.rounded())
                item["font"] = element.text.fontName
                item["bold"] = element.text.bold
                item["textColor"] = element.text.color.hex
                item["align"] = element.text.alignment.rawValue
            } else {
                if element.kind == .image && element.image.file.isEmpty {
                    item["emptyPhotoBox"] = true
                }
                item["fill"] = fillText(element.fill)
                if element.strokeWidth > 0 {
                    item["stroke"] = element.stroke.hex
                    item["strokeWidth"] = Int(element.strokeWidth.rounded())
                }
            }
            elements.append(item)
        }
        let payload: [String: Any] = [
            "width": Int(document.width.rounded()),
            "height": Int(document.height.rounded()),
            "page": index + 1,
            "background": fillText(page.background),
            "elements": elements
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    /// Applies actions to a page and returns how many changed the document.
    static func apply(_ actions: [[String: Any]], to document: inout DesignDocument, pageID: UUID, pictures: [Int: Picture] = [:]) -> Int {
        guard let pi = document.pages.firstIndex(where: { $0.id == pageID }) else { return 0 }
        var changed = 0
        for action in actions {
            let before = document
            switch (action["type"] as? String)?.lowercased() {
            case "update": update(action, document: &document, pi: pi, pictures: pictures)
            case "add_text": addText(action, document: &document, pi: pi)
            case "add_shape": addShape(action, document: &document, pi: pi)
            case "add_image": addImage(action, document: &document, pi: pi, pictures: pictures)
            case "add_card": addCard(action, document: &document, pi: pi, pictures: pictures)
            case "swap_cards": swapCards(action, document: &document, pi: pi)
            case "delete": delete(action, document: &document, pi: pi)
            case "front": reorder(action, document: &document, pi: pi, front: true)
            case "back": reorder(action, document: &document, pi: pi, front: false)
            case "background": background(action, document: &document, pi: pi)
            default: break
            }
            if document != before { changed += 1 }
        }
        return changed
    }

    private static func fillText(_ fill: DesignFill) -> String {
        switch fill {
        case .none: return "none"
        case .solid(let color): return color.hex
        case .gradient(let a, let b, _): return "\(a.hex) to \(b.hex)"
        }
    }

    private static func num(_ action: [String: Any], _ key: String) -> Double? {
        (action[key] as? NSNumber)?.doubleValue
    }

    private static func color(_ action: [String: Any], _ key: String) -> DesignColor? {
        guard let raw = action[key] as? String else { return nil }
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, s.allSatisfy({ $0.isHexDigit }) else { return nil }
        return DesignColor(hex: raw)
    }

    private static func find(_ document: DesignDocument, pi: Int, _ action: [String: Any]) -> Int? {
        guard let raw = action["id"] as? String else { return nil }
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !id.isEmpty else { return nil }
        let elements = document.pages[pi].elements
        if let exact = elements.firstIndex(where: { $0.id.uuidString.lowercased() == id }) { return exact }
        if id.count >= 8, let match = elements.firstIndex(where: { shortID($0.id) == id }) { return match }
        return nil
    }

    private static func update(_ action: [String: Any], document: inout DesignDocument, pi: Int, pictures: [Int: Picture]) {
        guard let i = find(document, pi: pi, action), !document.pages[pi].elements[i].locked else { return }
        var element = document.pages[pi].elements[i]
        if element.kind == .image,
           let key = (action["attachment"] as? NSNumber)?.intValue,
           let picture = pictures[key] {
            element.image.file = picture.file
        }
        let oldSize = element.text.size
        applyFields(action, to: &element)
        fitText(action, &element, oldSize: oldSize, page: document.size)
        document.pages[pi].elements[i] = element
    }

    private static func addText(_ action: [String: Any], document: inout DesignDocument, pi: Int) {
        guard let string = action["text"] as? String, !string.isEmpty else { return }
        var element = DesignElement.newText(string, fontSize: num(action, "fontSize") ?? 64, page: document.size)
        applyFields(action, to: &element)
        fitText(action, &element, oldSize: element.text.size, page: document.size)
        document.pages[pi].elements.append(element)
    }

    /// Grows a text box so bigger type is not squeezed, keeping its centre.
    private static func fitText(_ action: [String: Any], _ element: inout DesignElement, oldSize: Double, page: CGSize) {
        guard element.kind == .text, num(action, "fontSize") != nil else { return }
        let factor = max(1, element.text.size / max(1, oldSize))
        var wraps = 1.0
        if num(action, "width") == nil, factor > 1 {
            let wanted = element.width * factor
            let newWidth = max(element.width, min(wanted, page.width))
            wraps = max(1, (wanted / newWidth).rounded(.up))
            let oldX = element.x
            let oldRight = oldX + element.width
            switch element.text.alignment {
            case .left:
                break
            case .right:
                element.x -= newWidth - element.width
            case .center:
                element.x -= (newWidth - element.width) / 2
            }
            if oldX >= 0, element.x < 0 {
                element.x = 0
            }
            if oldRight <= page.width, element.x + newWidth > page.width {
                element.x = page.width - newWidth
            }
            element.width = newWidth
        }
        if num(action, "height") == nil {
            let lines = max(1, element.text.string.components(separatedBy: "\n").count)
            let needed = element.text.size * 1.25 * Double(lines)
            let newHeight = max(element.height * factor * wraps, needed)
            if newHeight > element.height {
                var newY = element.y - (newHeight - element.height) / 2
                if element.y >= 0, newY < 0 {
                    newY = 0
                }
                element.y = newY
                element.height = newHeight
            }
        }
    }

    private static func addShape(_ action: [String: Any], document: inout DesignDocument, pi: Int) {
        guard let raw = action["shape"] as? String,
              let kind = DesignElementKind(rawValue: raw.lowercased()),
              [.rectangle, .ellipse, .triangle, .star, .hexagon, .line, .arrow].contains(kind) else { return }
        var element = DesignElement.newShape(kind, page: document.size)
        applyFields(action, to: &element)
        document.pages[pi].elements.append(element)
    }

    private static func addImage(_ action: [String: Any], document: inout DesignDocument, pi: Int, pictures: [Int: Picture]) {
        guard let key = (action["attachment"] as? NSNumber)?.intValue,
              let p = pictures[key] else { return }
        if num(action, "x") == nil && num(action, "y") == nil {
            if let idx = document.pages[pi].elements.firstIndex(where: { $0.kind == .image && $0.image.file.isEmpty && !$0.locked }) {
                document.pages[pi].elements[idx].image.file = p.file
                return
            }
        }
        var element = DesignElement.newImage(file: p.file, natural: p.size, page: document.size)
        let w = num(action, "width")
        let h = num(action, "height")
        if let w = w, let h = h {
            element.width = max(1, w)
            element.height = max(1, h)
        } else if let w = w {
            element.width = max(1, w)
            element.height = max(1, w * p.size.height / p.size.width)
        } else if let h = h {
            element.height = max(1, h)
            element.width = max(1, h * p.size.width / p.size.height)
        }
        if w != nil || h != nil {
            if num(action, "x") == nil {
                element.x = (document.width - element.width) / 2
            }
            if num(action, "y") == nil {
                element.y = (document.height - element.height) / 2
            }
        }
        applyFields(action, to: &element)
        document.pages[pi].elements.append(element)
    }

    private static func addCard(_ action: [String: Any], document: inout DesignDocument, pi: Int, pictures: [Int: Picture]) {
        guard let name = (action["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return }
        let picture = (action["attachment"] as? NSNumber).flatMap { pictures[$0.intValue] }
        let size = document.size
        _ = DesignChatCards.add(name: name, pictureFile: picture?.file, to: &document.pages[pi], size: size)
    }

    private static func swapCards(_ action: [String: Any], document: inout DesignDocument, pi: Int) {
        guard let first = action["first"] as? String,
              let second = action["second"] as? String else { return }
        _ = DesignChatCards.swap(first, second, in: &document.pages[pi], size: document.size)
    }

    private static func delete(_ action: [String: Any], document: inout DesignDocument, pi: Int) {
        guard let i = find(document, pi: pi, action), !document.pages[pi].elements[i].locked else { return }
        document.pages[pi].elements.remove(at: i)
    }

    private static func reorder(_ action: [String: Any], document: inout DesignDocument, pi: Int, front: Bool) {
        guard let i = find(document, pi: pi, action), !document.pages[pi].elements[i].locked else { return }
        let element = document.pages[pi].elements.remove(at: i)
        if front {
            document.pages[pi].elements.append(element)
        } else {
            document.pages[pi].elements.insert(element, at: 0)
        }
    }

    private static func background(_ action: [String: Any], document: inout DesignDocument, pi: Int) {
        guard let first = color(action, "color") else { return }
        if let second = color(action, "color2") {
            document.pages[pi].background = .gradient(first, second, angle: num(action, "angle") ?? 90)
        } else {
            document.pages[pi].background = .solid(first)
        }
    }

    private static func applyFields(_ action: [String: Any], to element: inout DesignElement) {
        if let value = num(action, "x") { element.x = value }
        if let value = num(action, "y") { element.y = value }
        if let value = num(action, "width") { element.width = max(1, value) }
        if let value = num(action, "height") { element.height = max(1, value) }
        if let value = num(action, "rotation") { element.rotation = value }
        if let value = num(action, "opacity") { element.opacity = min(1, max(0, value)) }
        if let value = num(action, "strokeWidth") { element.strokeWidth = max(0, value) }
        if let value = num(action, "cornerRadius") { element.cornerRadius = max(0, value) }
        if let value = action["shadow"] as? Bool { element.shadow = value }
        if let value = color(action, "stroke") { element.stroke = value }
        if let value = action["fill"] as? String {
            if value.lowercased() == "none" {
                element.fill = .none
            } else if let value = color(action, "fill") {
                element.fill = .solid(value)
            }
        }
        guard element.kind == .text else { return }
        if let value = action["text"] as? String { element.text.string = value }
        if let value = num(action, "fontSize") { element.text.size = min(2000, max(1, value)) }
        if let value = action["font"] as? String { element.text.fontName = value }
        if let value = action["bold"] as? Bool { element.text.bold = value }
        if let value = action["italic"] as? Bool { element.text.italic = value }
        if let value = color(action, "textColor") { element.text.color = value }
        if let value = action["align"] as? String, let value = DesignTextAlignment(rawValue: value.lowercased()) {
            element.text.alignment = value
        }
    }
}
