import AppKit
import CoreImage

extension DesignRenderer {
    static func label(_ string: String, in rect: CGRect, size: Double, bold: Bool, color: DesignColor, ctx: CGContext) {
        var t = DesignElement(kind: .text)
        t.frame = rect
        t.text.string = string
        t.text.size = size
        t.text.bold = bold
        t.text.color = color
        drawText(t, in: ctx)
    }

    static func qrImage(_ string: String) -> CGImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(string.data(using: .utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)) else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }

    static func drawQR(_ e: DesignElement, in ctx: CGContext) {
        ctx.setFillColor(DesignColor.white.cgColor)
        ctx.fill(e.frame)
        guard let image = qrImage(e.qrText) else { return }
        let inset = e.frame.width * 0.04
        let side = min(e.frame.width, e.frame.height) - inset * 2
        let rect = CGRect(
            x: e.frame.midX - side / 2,
            y: e.frame.midY - side / 2,
            width: side,
            height: side
        )
        ctx.saveGState()
        ctx.interpolationQuality = .none
        drawUpright(image, in: rect, ctx: ctx)
        ctx.restoreGState()
    }

    static func drawTable(_ e: DesignElement, in ctx: CGContext) {
        let rows = e.table.rows
        ctx.setFillColor(DesignColor.white.cgColor)
        ctx.fill(e.frame)
        guard !rows.isEmpty else { return }
        let columns = rows.map(\.count).max() ?? 0
        guard columns > 0 else { return }
        let rowHeight = e.frame.height / CGFloat(rows.count)
        let colWidth = e.frame.width / CGFloat(columns)
        let fontSize = Double(rowHeight) * 0.42
        var headerColor = DesignColor(hex: "#4C6EF5")
        if case .solid(let c) = e.fill {
            headerColor = c
        }
        for (rowIndex, row) in rows.enumerated() {
            let isHeader = e.table.headerRow && rowIndex == 0
            let y = e.frame.minY + CGFloat(rowIndex) * rowHeight
            if isHeader {
                ctx.setFillColor(headerColor.cgColor)
                ctx.fill(CGRect(x: e.frame.minX, y: y, width: e.frame.width, height: rowHeight))
            }
            for (colIndex, cell) in row.enumerated() {
                let x = e.frame.minX + CGFloat(colIndex) * colWidth
                let rect = CGRect(x: x, y: y, width: colWidth, height: rowHeight)
                label(cell, in: rect, size: fontSize, bold: isHeader, color: isHeader ? .white : .black, ctx: ctx)
            }
        }
        ctx.setStrokeColor(CGColor(gray: 0.8, alpha: 1))
        ctx.setLineWidth(2)
        for rowIndex in 0...rows.count {
            let y = e.frame.minY + CGFloat(rowIndex) * rowHeight
            ctx.move(to: CGPoint(x: e.frame.minX, y: y))
            ctx.addLine(to: CGPoint(x: e.frame.maxX, y: y))
        }
        for colIndex in 0...columns {
            let x = e.frame.minX + CGFloat(colIndex) * colWidth
            ctx.move(to: CGPoint(x: x, y: e.frame.minY))
            ctx.addLine(to: CGPoint(x: x, y: e.frame.maxY))
        }
        ctx.strokePath()
    }
}
