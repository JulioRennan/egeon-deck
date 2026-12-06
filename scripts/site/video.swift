// O que o site precisa fazer com os vídeos gravados, pela AVFoundation (sem
// ffmpeg na máquina):
//
//   video info <in.mp4>                          duração, tamanho e bytes
//   video quadro <in.mp4> <segundos> <out.png>   um quadro, para o poster
//   video editar <out.mp4> <largura> <trecho>...  junta trechos, cada um
//       arquivo:início:fim:fator (fator 4 = 4× mais rápido), e redimensiona
//       para a largura dada
//   video comprimir <in.mp4> <out.mp4> <kbps>    recodifica em H.264 no
//       bitrate dado (o export da AVFoundation não deixa escolher)
//
//   swiftc -O scripts/site/video.swift -o /tmp/video
import AVFoundation
import CoreImage
import Foundation
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("video: \(message)\n".data(using: .utf8)!)
    exit(1)
}

func asset(_ path: String) -> AVURLAsset {
    AVURLAsset(url: URL(fileURLWithPath: path))
}

func info(_ path: String) async throws {
    let a = asset(path)
    let duration = try await a.load(.duration).seconds
    guard let track = try await a.loadTracks(withMediaType: .video).first else { fail("sem vídeo") }
    let size = try await track.load(.naturalSize)
    let bytes = (try FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
    print("{\"duration\":\(String(format: "%.2f", duration)),\"width\":\(Int(size.width)),\"height\":\(Int(size.height)),\"bytes\":\(bytes)}")
}

func frame(_ path: String, at seconds: Double, to out: String) async throws {
    let generator = AVAssetImageGenerator(asset: asset(path))
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    let (image, _) = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600))
    let url = URL(fileURLWithPath: out) as CFURL
    guard let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else { fail("png") }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fail("png") }
    print(out)
}

func edit(out: String, width: Int, pieces: [String]) async throws {
    let composition = AVMutableComposition()
    guard let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { fail("faixa") }
    var cursor = CMTime.zero
    var natural = CGSize.zero
    for piece in pieces {
        let parts = piece.split(separator: ":").map(String.init)
        guard parts.count == 4, let start = Double(parts[1]), let end = Double(parts[2]), let factor = Double(parts[3])
        else { fail("trecho inválido \(piece) (arquivo:início:fim:fator)") }
        let source = asset(parts[0])
        guard let sourceTrack = try await source.loadTracks(withMediaType: .video).first else { fail("sem vídeo em \(parts[0])") }
        natural = try await sourceTrack.load(.naturalSize)
        let total = try await source.load(.duration).seconds
        let range = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 600),
            end: CMTime(seconds: end < 0 ? total : min(end, total), preferredTimescale: 600))
        try track.insertTimeRange(range, of: sourceTrack, at: cursor)
        let scaled = CMTime(seconds: range.duration.seconds / factor, preferredTimescale: 600)
        track.scaleTimeRange(CMTimeRange(start: cursor, duration: range.duration), toDuration: scaled)
        cursor = cursor + scaled
    }

    let scale = CGFloat(width) / natural.width
    let size = CGSize(width: CGFloat(width), height: (natural.height * scale / 2).rounded() * 2)
    let video = AVMutableVideoComposition()
    video.renderSize = size
    video.frameDuration = CMTime(value: 1, timescale: 30)
    let instruction = AVMutableVideoCompositionInstruction()
    instruction.timeRange = CMTimeRange(start: .zero, duration: cursor)
    let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
    layer.setTransform(CGAffineTransform(scaleX: scale, y: scale), at: .zero)
    instruction.layerInstructions = [layer]
    video.instructions = [instruction]

    try? FileManager.default.removeItem(atPath: out)
    guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)
    else { fail("exportação") }
    export.videoComposition = video
    // Com o índice no fim, o navegador baixa o vídeo quase inteiro antes de tocar.
    export.shouldOptimizeForNetworkUse = true
    try await export.export(to: URL(fileURLWithPath: out), as: .mp4)
    try await info(out)
}

func compress(_ input: String, to out: String, kbps: Int) async throws {
    let source = asset(input)
    guard let track = try await source.loadTracks(withMediaType: .video).first else { fail("sem vídeo em \(input)") }
    let size = try await track.load(.naturalSize)
    let reader = try AVAssetReader(asset: source)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    ])
    reader.add(output)
    try? FileManager.default.removeItem(atPath: out)
    let writer = try AVAssetWriter(outputURL: URL(fileURLWithPath: out), fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: Int(size.width),
        AVVideoHeightKey: Int(size.height),
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: kbps * 1000,
            AVVideoMaxKeyFrameIntervalKey: 60,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        ],
    ])
    writer.add(input)
    writer.shouldOptimizeForNetworkUse = true
    reader.startReading()
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    while let buffer = output.copyNextSampleBuffer() {
        while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
        input.append(buffer)
    }
    guard reader.status == .completed else { fail("leitura: \(String(describing: reader.error))") }
    input.markAsFinished()
    await writer.finishWriting()
    guard writer.status == .completed else { fail("escrita: \(String(describing: writer.error))") }
    try await info(out)
}

let args = Array(CommandLine.arguments.dropFirst())
Task {
    do {
        switch args.first {
        case "info" where args.count == 2: try await info(args[1])
        case "quadro" where args.count == 4: try await frame(args[1], at: Double(args[2]) ?? 0, to: args[3])
        case "comprimir" where args.count == 4: try await compress(args[1], to: args[2], kbps: Int(args[3]) ?? 1500)
        case "editar" where args.count >= 4: try await edit(out: args[1], width: Int(args[2]) ?? 1600, pieces: Array(args[3...]))
        default: fail("uso: video info|quadro|editar … (ver o cabeçalho do arquivo)")
        }
        exit(0)
    } catch {
        fail("\(error)")
    }
}
RunLoop.main.run()
