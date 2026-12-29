// O ícone do dev de uma feature: o do dev com outra cor de fundo e uma etiqueta.
//
//   swift feature_icon.swift <app-icon-dev.png> <saida.png> <#cor> <ETIQUETA>
import AppKit

let args = CommandLine.arguments
guard args.count == 5,
      let data = FileManager.default.contents(atPath: args[1]),
      let source = NSBitmapImageRep(data: data),
      let hex = Int(args[3].dropFirst(), radix: 16)
else {
    FileHandle.standardError.write(Data("uso: feature_icon.swift <base.png> <saida.png> <#cor> <ETIQUETA>\n".utf8))
    exit(1)
}
let side = 1024
let target = [16, 8, 0].map { CGFloat((hex >> $0) & 0xFF) / 255 }

guard let image = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: side * 4, bitsPerPixel: 32),
    let context = NSGraphicsContext(bitmapImageRep: image),
    let pixels = image.bitmapData
else { exit(1) }

NSGraphicsContext.current = context
let canvas = NSRect(x: 0, y: 0, width: side, height: side)
source.draw(in: canvas)
context.flushGraphics()

// O desenho é branco sobre uma cor só. O vermelho é o canal em que o azul do
// dev mais se afasta do branco, e diz quanto de branco há em cada pixel, borda
// suavizada inclusive.
let sample = (side / 2) * side * 4 + 140 * 4
let base = CGFloat(pixels[sample]) / 255
for i in stride(from: 0, to: side * side * 4, by: 4) {
    let alpha = CGFloat(pixels[i + 3]) / 255
    guard alpha > 0 else { continue }
    let red = CGFloat(pixels[i]) / 255 / alpha
    let white = min(max((red - base) / (1 - base), 0), 1)
    for c in 0..<3 {
        pixels[i + c] = UInt8(((target[c] + white * (1 - target[c])) * alpha * 255).rounded())
    }
}

let label = args[4] as NSString
var size: CGFloat = 176
func attributes() -> [NSAttributedString.Key: Any] {
    [.font: NSFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: NSColor.white]
}
let widest: CGFloat = 660
while label.size(withAttributes: attributes()).width > widest { size -= 4 }
let text = label.size(withAttributes: attributes())
let box = NSRect(x: (1024 - max(text.width + 120, 500)) / 2, y: 124,
                 width: max(text.width + 120, 500), height: 200)
NSColor.white.setFill()
NSBezierPath(roundedRect: box, xRadius: 52, yRadius: 52).fill()
NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 1).setFill()
NSBezierPath(roundedRect: box.insetBy(dx: 8, dy: 8), xRadius: 44, yRadius: 44).fill()
label.draw(at: NSPoint(x: box.midX - text.width / 2, y: box.midY - text.height / 2),
           withAttributes: attributes())
context.flushGraphics()

guard let png = image.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: args[2]))
