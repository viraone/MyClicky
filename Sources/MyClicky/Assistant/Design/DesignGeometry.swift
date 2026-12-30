import Foundation
import CoreGraphics

enum DesignHandle: CaseIterable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
}

enum DesignGeometry {
    static func rotate(_ p: CGPoint, around c: CGPoint, degrees: Double) -> CGPoint {
        let rad = degrees * .pi / 180
        let dx = p.x - c.x
        let dy = p.y - c.y
        let cosA = cos(rad)
        let sinA = sin(rad)
        return CGPoint(
            x: c.x + dx * cosA - dy * sinA,
            y: c.y + dx * sinA + dy * cosA
        )
    }

    static func contains(_ e: DesignElement, _ p: CGPoint) -> Bool {
        let c = CGPoint(x: e.frame.midX, y: e.frame.midY)
        let local = rotate(p, around: c, degrees: -e.rotation)
        return e.frame.insetBy(dx: -4, dy: -4).contains(local)
    }

    static func hitTest(_ p: CGPoint, in page: DesignPage) -> UUID? {
        for e in page.elements.reversed() {
            if contains(e, p) { return e.id }
        }
        return nil
    }

    static func handlePoint(_ h: DesignHandle, of e: DesignElement) -> CGPoint {
        let c = CGPoint(x: e.frame.midX, y: e.frame.midY)
        let f = e.frame
        let local: CGPoint
        switch h {
        case .topLeft: local = CGPoint(x: f.minX, y: f.minY)
        case .top: local = CGPoint(x: f.midX, y: f.minY)
        case .topRight: local = CGPoint(x: f.maxX, y: f.minY)
        case .right: local = CGPoint(x: f.maxX, y: f.midY)
        case .bottomRight: local = CGPoint(x: f.maxX, y: f.maxY)
        case .bottom: local = CGPoint(x: f.midX, y: f.maxY)
        case .bottomLeft: local = CGPoint(x: f.minX, y: f.maxY)
        case .left: local = CGPoint(x: f.minX, y: f.midY)
        }
        return rotate(local, around: c, degrees: e.rotation)
    }

    static func resize(_ e: DesignElement, handle: DesignHandle, to p: CGPoint, keepAspect: Bool) -> DesignElement {
        let c = CGPoint(x: e.frame.midX, y: e.frame.midY)
        let local = rotate(p, around: c, degrees: -e.rotation)
        let f = e.frame
        let oldW = f.width
        let oldH = f.height

        var newLeft = f.minX
        var newRight = f.maxX
        var newTop = f.minY
        var newBottom = f.maxY

        switch handle {
        case .topLeft: newLeft = local.x; newTop = local.y
        case .top: newTop = local.y
        case .topRight: newRight = local.x; newTop = local.y
        case .right: newRight = local.x
        case .bottomRight: newRight = local.x; newBottom = local.y
        case .bottom: newBottom = local.y
        case .bottomLeft: newLeft = local.x; newBottom = local.y
        case .left: newLeft = local.x
        }

        var newW = max(newRight - newLeft, 8)
        var newH = max(newBottom - newTop, 8)

        let isCorner: Bool = {
            switch handle {
            case .topLeft, .topRight, .bottomRight, .bottomLeft: return true
            default: return false
            }
        }()

        if keepAspect && isCorner {
            let scale = max(newW / oldW, newH / oldH)
            newW = oldW * scale
            newH = oldH * scale
        }

        var newCenterX: CGFloat
        var newCenterY: CGFloat

        switch handle {
        case .topLeft:
            newCenterX = f.maxX - newW / 2
            newCenterY = f.maxY - newH / 2
        case .top:
            newCenterX = f.midX
            newCenterY = f.maxY - newH / 2
        case .topRight:
            newCenterX = f.minX + newW / 2
            newCenterY = f.maxY - newH / 2
        case .right:
            newCenterX = f.minX + newW / 2
            newCenterY = f.midY
        case .bottomRight:
            newCenterX = f.minX + newW / 2
            newCenterY = f.minY + newH / 2
        case .bottom:
            newCenterX = f.midX
            newCenterY = f.minY + newH / 2
        case .bottomLeft:
            newCenterX = f.maxX - newW / 2
            newCenterY = f.minY + newH / 2
        case .left:
            newCenterX = f.maxX - newW / 2
            newCenterY = f.midY
        }

        let rotatedCenter = rotate(
            CGPoint(x: newCenterX, y: newCenterY),
            around: c,
            degrees: e.rotation
        )

        var newFrame = CGRect(
            x: rotatedCenter.x - newW / 2,
            y: rotatedCenter.y - newH / 2,
            width: newW,
            height: newH
        )

        var result = e
        result.frame = newFrame

        if e.kind == .text && isCorner && oldH > 0 {
            result.text.size *= newH / oldH
        }

        return result
    }

    static func snap(
        _ moving: CGRect,
        others: [CGRect],
        pageSize: CGSize,
        grid: Double?,
        threshold: Double
    ) -> (dx: Double, dy: Double, vertical: [Double], horizontal: [Double]) {
        let xLines: [Double] = {
            var lines: [Double] = [0, Double(pageSize.width) / 2, Double(pageSize.width)]
            for r in others {
                lines.append(Double(r.minX))
                lines.append(Double(r.midX))
                lines.append(Double(r.maxX))
            }
            return lines
        }()

        let yLines: [Double] = {
            var lines: [Double] = [0, Double(pageSize.height) / 2, Double(pageSize.height)]
            for r in others {
                lines.append(Double(r.minY))
                lines.append(Double(r.midY))
                lines.append(Double(r.maxY))
            }
            return lines
        }()

        let xPoints: [Double] = [Double(moving.minX), Double(moving.midX), Double(moving.maxX)]
        let yPoints: [Double] = [Double(moving.minY), Double(moving.midY), Double(moving.maxY)]

        var dx: Double = 0
        var dy: Double = 0
        var vertical: [Double] = []
        var horizontal: [Double] = []

        var bestDist = threshold
        for line in xLines {
            for point in xPoints {
                let d = abs(line - point)
                if d <= bestDist {
                    bestDist = d
                    dx = line - point
                    vertical = [line]
                }
            }
        }

        bestDist = threshold
        for line in yLines {
            for point in yPoints {
                let d = abs(line - point)
                if d <= bestDist {
                    bestDist = d
                    dy = line - point
                    horizontal = [line]
                }
            }
        }

        if vertical.isEmpty, let g = grid, g > 0 {
            let snapped = (moving.minX.doubleValue / g).rounded() * g
            if abs(snapped - moving.minX.doubleValue) <= threshold {
                dx = snapped - moving.minX.doubleValue
            }
        }

        if horizontal.isEmpty, let g = grid, g > 0 {
            let snapped = (moving.minY.doubleValue / g).rounded() * g
            if abs(snapped - moving.minY.doubleValue) <= threshold {
                dy = snapped - moving.minY.doubleValue
            }
        }

        return (dx, dy, vertical, horizontal)
    }
}

private extension CGFloat {
    var doubleValue: Double { Double(self) }
}
