// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import AppKit

let args = CommandLine.arguments
let outPath = args.count > 1 ? args[1] : "test-plain.pdf"
let pages = args.count > 2 ? (Int(args[2]) ?? 12) : 12
let pageRect = CGRect(x: 0, y: 0, width: 1280, height: 720)
var mediaBox = pageRect
guard let context = CGContext(URL(fileURLWithPath: outPath) as CFURL, mediaBox: &mediaBox, nil) else {
    exit(1)
}

for index in 1...pages {
    context.beginPDFPage(nil)
    context.saveGState()
    context.setFillColor(NSColor(calibratedHue: CGFloat(index - 1) / CGFloat(max(1, pages)),
                                 saturation: 0.18, brightness: 0.98, alpha: 1).cgColor)
    context.fill(pageRect)
    let text = NSAttributedString(
        string: "Slide \(index)",
        attributes: [
            .font: NSFont.boldSystemFont(ofSize: 120),
            .foregroundColor: NSColor(white: 0.14, alpha: 1),
        ]
    )
    let graphics = NSGraphicsContext(cgContext: context, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let textSize = text.size()
    text.draw(at: CGPoint(x: (pageRect.width - textSize.width) / 2,
                          y: (pageRect.height - textSize.height) / 2))
    NSGraphicsContext.restoreGraphicsState()
    context.restoreGState()
    context.endPDFPage()
}
context.closePDF()
print("Wrote \(pages)-page plain deck → \(outPath)")
