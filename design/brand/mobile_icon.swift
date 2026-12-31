// O ícone do celular a partir do mestre do PC. O mestre traz a margem e os
// cantos do macOS; no celular quem recorta é o sistema, então o desenho enche o
// quadro e o braço segue até a borda, em vez de parar no canto arredondado.
//
//   swift mobile_icon.swift <mestre.png> <saida.png> <lado> <quadro>
//
// <quadro>: quanto do mestre aparece, em pontos dele. 824 é o quadrado do
// desenho (iOS); 1236 deixa a sobra que o ícone adaptável do Android pede.
import AppKit

let args = CommandLine.arguments
guard args.count == 5,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
      let master = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let side = Int(args[3]), let frame = Double(args[4]),
      let bitmap = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: args[1]))),
      let context = CGContext(
          data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpace(name: CGColorSpace.sRGB)!,
          // Sem canal alfa: o iOS recusa ícone transparente.
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
else {
    FileHandle.standardError.write(Data("uso: mobile_icon.swift <mestre.png> <saida.png> <lado> <quadro>\n".utf8))
    exit(1)
}

// Pelos bytes, não por `colorAt`: ele devolve a cor noutro espaço, e o fundo
// sairia em dois tons.
func color(x: Int, y: Int) -> CGColor {
    var pixel = [Int](repeating: 0, count: 4)
    bitmap.getPixel(&pixel, atX: x, y: y)
    let rgb = pixel.prefix(3).map { CGFloat($0) / 255 }
    return CGColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
}

context.setFillColor(color(x: 512, y: 120))
context.fill(CGRect(x: 0, y: 0, width: side, height: side))
context.interpolationQuality = .high
context.scaleBy(x: Double(side) / frame, y: Double(side) / frame)
context.translateBy(x: frame / 2 - 512, y: frame / 2 - 512)
context.draw(master, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))

let reach: [(Double, Double)] = [
    (722, 100), (1067, -106), (1130, -106), (1130, 30), (867, 152), (835, 163), (760, 130),
]
context.setFillColor(color(x: 780, y: 130))
context.addLines(between: reach.map { CGPoint(x: $0.0, y: 1024 - $0.1) })
context.closePath()
context.fillPath()

let out = URL(fileURLWithPath: args[2]) as CFURL
guard let image = context.makeImage(),
      let file = CGImageDestinationCreateWithURL(out, "public.png" as CFString, 1, nil)
else { exit(1) }
CGImageDestinationAddImage(file, image, nil)
exit(CGImageDestinationFinalize(file) ? 0 : 1)
