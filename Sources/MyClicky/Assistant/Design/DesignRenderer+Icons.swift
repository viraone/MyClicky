import CoreGraphics

extension DesignRenderer {

    static func iconPath(_ icon: DesignIcon, in rect: CGRect) -> CGPath {
        let side = min(rect.width, rect.height)
        let ox = rect.origin.x + (rect.width - side) / 2
        let oy = rect.origin.y + (rect.height - side) / 2
        var t = CGAffineTransform(translationX: ox, y: oy).scaledBy(x: side, y: side)
        let p = CGMutablePath()
        switch icon {
        case .star: star(p)
        case .heart: heart(p)
        case .check: check(p)
        case .cross: cross(p)
        case .pin: pin(p)
        case .mic: mic(p)
        case .ticket: ticket(p)
        case .calendar: calendar(p)
        case .clock: clock(p)
        case .play: play(p)
        case .bolt: bolt(p)
        case .music: music(p)
        }
        return p.copy(using: &t) ?? p
    }

    static func drawIcon(_ e: DesignElement, in ctx: CGContext) {
        let path = iconPath(e.icon, in: e.frame)
        fill(e.fill, path: path, bounds: e.frame, in: ctx)
        if e.strokeWidth > 0 {
            ctx.addPath(path)
            ctx.setStrokeColor(e.stroke.cgColor)
            ctx.setLineWidth(e.strokeWidth)
            ctx.strokePath()
        }
    }

    private static func star(_ p: CGMutablePath) {
        for i in 0..<10 {
            let a = Double(i) * .pi / 5 - .pi / 2
            let r = i % 2 == 0 ? 0.5 : 0.2
            let pt = CGPoint(x: 0.5 + r * cos(a), y: 0.5 + r * sin(a))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
    }

    private static func heart(_ p: CGMutablePath) {
        p.move(to: CGPoint(x: 0.5, y: 0.88))
        p.addCurve(to: CGPoint(x: 0.05, y: 0.35),
                   control1: CGPoint(x: 0.2, y: 0.75), control2: CGPoint(x: 0.05, y: 0.55))
        p.addCurve(to: CGPoint(x: 0.5, y: 0.15),
                   control1: CGPoint(x: 0.05, y: 0.1), control2: CGPoint(x: 0.3, y: 0.05))
        p.addCurve(to: CGPoint(x: 0.95, y: 0.35),
                   control1: CGPoint(x: 0.7, y: 0.05), control2: CGPoint(x: 0.95, y: 0.1))
        p.addCurve(to: CGPoint(x: 0.5, y: 0.88),
                   control1: CGPoint(x: 0.95, y: 0.55), control2: CGPoint(x: 0.8, y: 0.75))
        p.closeSubpath()
    }

    private static func check(_ p: CGMutablePath) {
        let pts: [(CGFloat, CGFloat)] = [
            (0.12, 0.50), (0.38, 0.76), (0.88, 0.22),
            (0.88, 0.42), (0.38, 0.96), (0.12, 0.70)
        ]
        for (i, pt) in pts.enumerated() {
            let c = CGPoint(x: pt.0, y: pt.1)
            i == 0 ? p.move(to: c) : p.addLine(to: c)
        }
        p.closeSubpath()
    }

    private static func cross(_ p: CGMutablePath) {
        let pts: [(CGFloat, CGFloat)] = [
            (0.15, 0.08), (0.5, 0.36), (0.85, 0.08),
            (0.92, 0.15), (0.57, 0.5), (0.92, 0.85),
            (0.85, 0.92), (0.5, 0.64), (0.15, 0.92),
            (0.08, 0.85), (0.43, 0.5), (0.08, 0.15)
        ]
        for (i, pt) in pts.enumerated() {
            let c = CGPoint(x: pt.0, y: pt.1)
            i == 0 ? p.move(to: c) : p.addLine(to: c)
        }
        p.closeSubpath()
    }

    private static func pin(_ p: CGMutablePath) {
        p.addEllipse(in: CGRect(x: 0.2, y: 0.05, width: 0.6, height: 0.6))
        p.move(to: CGPoint(x: 0.245, y: 0.5))
        p.addLine(to: CGPoint(x: 0.755, y: 0.5))
        p.addLine(to: CGPoint(x: 0.5, y: 0.96))
        p.closeSubpath()
        p.move(to: CGPoint(x: 0.62, y: 0.35))
        p.addArc(center: CGPoint(x: 0.5, y: 0.35), radius: 0.12, startAngle: .pi * 2, endAngle: 0, clockwise: true)
        p.closeSubpath()
    }

    private static func mic(_ p: CGMutablePath) {
        p.addRoundedRect(in: CGRect(x: 0.38, y: 0.05, width: 0.24, height: 0.52),
                         cornerWidth: 0.12, cornerHeight: 0.12)
        p.addRect(CGRect(x: 0.47, y: 0.62, width: 0.06, height: 0.22))
        p.addRect(CGRect(x: 0.30, y: 0.84, width: 0.40, height: 0.08))
    }

    private static func ticket(_ p: CGMutablePath) {
        let r = CGRect(x: 0.05, y: 0.25, width: 0.90, height: 0.50)
        let cr: CGFloat = 0.08
        p.move(to: CGPoint(x: r.minX + cr, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - cr, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - cr, y: r.minY + cr), radius: cr,
                 startAngle: -Double.pi / 2, endAngle: 0, clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY - 0.08))
        p.addArc(center: CGPoint(x: r.maxX, y: r.midY), radius: 0.08,
                 startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cr))
        p.addArc(center: CGPoint(x: r.maxX - cr, y: r.maxY - cr), radius: cr,
                 startAngle: 0, endAngle: .pi / 2, clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + cr, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + cr, y: r.maxY - cr), radius: cr,
                 startAngle: .pi / 2, endAngle: .pi, clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.midY + 0.08))
        p.addArc(center: CGPoint(x: r.minX, y: r.midY), radius: 0.08,
                 startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + cr))
        p.addArc(center: CGPoint(x: r.minX + cr, y: r.minY + cr), radius: cr,
                 startAngle: .pi, endAngle: -.pi / 2, clockwise: false)
        p.closeSubpath()
    }

    private static func calendar(_ p: CGMutablePath) {
        let r = CGRect(x: 0.1, y: 0.18, width: 0.8, height: 0.72)
        let cr: CGFloat = 0.08
        p.move(to: CGPoint(x: r.minX + cr, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - cr, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - cr, y: r.minY + cr), radius: cr,
                 startAngle: -.pi / 2, endAngle: 0, clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cr))
        p.addArc(center: CGPoint(x: r.maxX - cr, y: r.maxY - cr), radius: cr,
                 startAngle: 0, endAngle: .pi / 2, clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + cr, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + cr, y: r.maxY - cr), radius: cr,
                 startAngle: .pi / 2, endAngle: .pi, clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + cr))
        p.addArc(center: CGPoint(x: r.minX + cr, y: r.minY + cr), radius: cr,
                 startAngle: .pi, endAngle: -.pi / 2, clockwise: false)
        p.closeSubpath()
        p.addRoundedRect(in: CGRect(x: 0.25, y: 0.06, width: 0.08, height: 0.22),
                         cornerWidth: 0.04, cornerHeight: 0.04)
        p.addRoundedRect(in: CGRect(x: 0.67, y: 0.06, width: 0.08, height: 0.22),
                         cornerWidth: 0.04, cornerHeight: 0.04)
        p.addRect(CGRect(x: 0.1, y: 0.38, width: 0.8, height: 0.04))
    }

    private static func clock(_ p: CGMutablePath) {
        p.addEllipse(in: CGRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9))
        // One L-shaped hole, wound against the circle so the hands show through.
        let hands: [(CGFloat, CGFloat)] = [(0.47, 0.2), (0.47, 0.53), (0.75, 0.53), (0.75, 0.47), (0.53, 0.47), (0.53, 0.2)]
        for (i, pt) in hands.enumerated() {
            let c = CGPoint(x: pt.0, y: pt.1)
            i == 0 ? p.move(to: c) : p.addLine(to: c)
        }
        p.closeSubpath()
    }

    private static func play(_ p: CGMutablePath) {
        p.move(to: CGPoint(x: 0.2, y: 0.1))
        p.addLine(to: CGPoint(x: 0.85, y: 0.5))
        p.addLine(to: CGPoint(x: 0.2, y: 0.9))
        p.closeSubpath()
    }

    private static func bolt(_ p: CGMutablePath) {
        let pts: [(CGFloat, CGFloat)] = [
            (0.6, 0.05), (0.25, 0.52), (0.45, 0.52),
            (0.35, 0.95), (0.75, 0.42), (0.55, 0.42)
        ]
        for (i, pt) in pts.enumerated() {
            let c = CGPoint(x: pt.0, y: pt.1)
            i == 0 ? p.move(to: c) : p.addLine(to: c)
        }
        p.closeSubpath()
    }

    private static func music(_ p: CGMutablePath) {
        p.addEllipse(in: CGRect(x: 0.08, y: 0.72, width: 0.22, height: 0.18))
        p.addEllipse(in: CGRect(x: 0.55, y: 0.62, width: 0.22, height: 0.18))
        p.addRect(CGRect(x: 0.26, y: 0.12, width: 0.05, height: 0.68))
        p.addRect(CGRect(x: 0.73, y: 0.08, width: 0.05, height: 0.62))
        p.addRect(CGRect(x: 0.26, y: 0.08, width: 0.52, height: 0.08))
    }
}
