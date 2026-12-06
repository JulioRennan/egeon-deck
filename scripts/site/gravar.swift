// Grava UMA janela num .mp4 H.264, pela ScreenCaptureKit: sai só a janela,
// mesmo coberta por outras, e sem tocar no mouse nem no teclado de ninguém.
//
//   swiftc -O scripts/site/gravar.swift -o /tmp/gravar
//   /tmp/gravar --pid <pid> --out clip.mp4 [--seconds 20] [--fps 30] [--scale 2]
//
// Para antes do tempo quando o arquivo <out>.stop aparece (`touch`), para um
// roteiro que não sabe de antemão quanto a cena dura.
import AppKit
import AVFoundation
import CoreMedia
import Foundation
import ScreenCaptureKit

struct Options {
    var pid: pid_t = 0
    var out = "gravacao.mp4"
    var seconds = 20.0
    var fps = 30
    var scale = 2.0
}

func parse() -> Options {
    var options = Options()
    var args = CommandLine.arguments.dropFirst().makeIterator()
    while let arg = args.next() {
        guard let value = args.next() else { break }
        switch arg {
        case "--pid": options.pid = pid_t(value) ?? 0
        case "--out": options.out = value
        case "--seconds": options.seconds = Double(value) ?? options.seconds
        case "--fps": options.fps = Int(value) ?? options.fps
        case "--scale": options.scale = Double(value) ?? options.scale
        default: FileHandle.standardError.write("opção desconhecida \(arg)\n".data(using: .utf8)!)
        }
    }
    return options
}

final class Recorder: NSObject, SCStreamOutput {
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    var started = false
    var frames = 0

    init(url: URL, width: Int, height: Int, fps: Int) throws {
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: width * height * 3,
                AVVideoMaxKeyFrameIntervalKey: fps * 2,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ],
        ])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, buffer.isValid else { return }
        // A ScreenCaptureKit manda quadro "idle" quando nada mudou: sem imagem,
        // e o AVAssetWriter recusa quadro sem pixel.
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
            as? [[SCStreamFrameInfo: Any]],
            let raw = attachments.first?[.status] as? Int,
            SCFrameStatus(rawValue: raw) == .complete
        else { return }
        if !started {
            writer.startWriting()
            writer.startSession(atSourceTime: buffer.presentationTimeStamp)
            started = true
        }
        if input.isReadyForMoreMediaData {
            input.append(buffer)
            frames += 1
        }
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("gravar: \(message)\n".data(using: .utf8)!)
    exit(1)
}

// Sem uma conexão com o window server, a ScreenCaptureKit aborta no primeiro
// acesso (CGS_REQUIRE_INIT).
_ = NSApplication.shared
let options = parse()
guard options.pid > 0 else { fail("--pid é obrigatório") }

Task {
    do {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
        let windows = content.windows.filter {
            $0.owningApplication?.processID == options.pid && $0.frame.width > 200 && $0.isOnScreen
        }
        guard let window = windows.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height })
        else { fail("nenhuma janela do pid \(options.pid)") }

        let width = Int(window.frame.width * options.scale) / 2 * 2
        let height = Int(window.frame.height * options.scale) / 2 * 2
        let config = SCStreamConfiguration()
        config.width = width
        config.height = height
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(options.fps))
        config.showsCursor = false
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.queueDepth = 6

        let url = URL(fileURLWithPath: options.out)
        let recorder = try Recorder(url: url, width: width, height: height, fps: options.fps)
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: config, delegate: nil)
        try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: DispatchQueue(label: "gravar"))
        try await stream.startCapture()

        let stopFile = options.out + ".stop"
        try? FileManager.default.removeItem(atPath: stopFile)
        let deadline = Date().addingTimeInterval(options.seconds)
        while Date() < deadline && !FileManager.default.fileExists(atPath: stopFile) {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        try await stream.stopCapture()
        try? FileManager.default.removeItem(atPath: stopFile)
        guard recorder.started else { fail("nenhum quadro capturado") }
        recorder.input.markAsFinished()
        await recorder.writer.finishWriting()
        print("{\"out\":\"\(options.out)\",\"frames\":\(recorder.frames),\"width\":\(width),\"height\":\(height)}")
        exit(0)
    } catch {
        fail("\(error)")
    }
}
RunLoop.main.run()
