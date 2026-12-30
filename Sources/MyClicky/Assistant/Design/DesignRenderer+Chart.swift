import AppKit

extension DesignRenderer {
    static func drawChart(_ e: DesignElement, in ctx: CGContext) {
        var palette: [DesignColor] = []
        if case .solid(let c) = e.fill {
            palette.append(c)
        }
        for hex in ["#F59F00", "#37B24D", "#F03E3E", "#7048E8", "#1098AD"] {
            palette.append(DesignColor(hex: hex))
        }
        let values = e.chart.values.map { max($0, 0.0) }
        guard !values.isEmpty else { return }
        let maxVal = values.max() ?? 0
        guard maxVal > 0 else { return }
        let frame = e.frame
        let labelHeight = frame.height * 0.12
        let plot = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height - labelHeight)
        let fontSize = labelHeight * 0.6
        let count = values.count

        switch e.chart.type {
        case .bar:
            let slot = plot.width / CGFloat(count)
            let barWidth = slot * 0.8
            for (i, v) in values.enumerated() {
                let color = palette[i % palette.count]
                let h = plot.height * CGFloat(v / maxVal)
                let x = plot.minX + CGFloat(i) * slot + (slot - barWidth) / 2
                let y = plot.maxY - h
                ctx.setFillColor(color.cgColor)
                ctx.fill(CGRect(x: x, y: y, width: barWidth, height: h))
                if i < e.chart.labels.count {
                    label(e.chart.labels[i], in: CGRect(x: plot.minX + CGFloat(i) * slot, y: plot.maxY, width: slot, height: labelHeight), size: fontSize, bold: false, color: .black, ctx: ctx)
                }
            }
        case .line:
            let slot = plot.width / CGFloat(count)
            let lineWidth = max(4, frame.width * 0.008)
            let dotRadius = lineWidth * 1.5
            var points: [CGPoint] = []
            for (i, v) in values.enumerated() {
                let cx = plot.minX + CGFloat(i) * slot + slot / 2
                let cy = plot.maxY - plot.height * CGFloat(v / maxVal)
                points.append(CGPoint(x: cx, y: cy))
            }
            ctx.setStrokeColor(palette[0].cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.beginPath()
            ctx.move(to: points[0])
            for p in points.dropFirst() {
                ctx.addLine(to: p)
            }
            ctx.strokePath()
            for (i, p) in points.enumerated() {
                let color = palette[i % palette.count]
                ctx.setFillColor(color.cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - dotRadius, y: p.y - dotRadius, width: dotRadius * 2, height: dotRadius * 2))
                if i < e.chart.labels.count {
                    label(e.chart.labels[i], in: CGRect(x: plot.minX + CGFloat(i) * slot, y: plot.maxY, width: slot, height: labelHeight), size: fontSize, bold: false, color: .black, ctx: ctx)
                }
            }
        case .pie:
            let cx = frame.midX
            let cy = frame.midY
            let radius = min(frame.width, frame.height) / 2
            var startAngle = -CGFloat.pi / 2
            let total = values.reduce(0, +)
            for (i, v) in values.enumerated() {
                let sweep = CGFloat(v / total) * 2 * .pi
                let endAngle = startAngle + sweep
                let color = palette[i % palette.count]
                ctx.setFillColor(color.cgColor)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: cx, y: cy))
                ctx.addArc(center: CGPoint(x: cx, y: cy), radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
                ctx.closePath()
                ctx.fillPath()
                let mid = startAngle + sweep / 2
                let lx = cx + cos(mid) * radius * 0.65
                let ly = cy + sin(mid) * radius * 0.65
                if i < e.chart.labels.count {
                    label(e.chart.labels[i], in: CGRect(x: lx - 30, y: ly - fontSize / 2, width: 60, height: fontSize), size: fontSize, bold: false, color: .white, ctx: ctx)
                }
                startAngle = endAngle
            }
        }
    }
}
