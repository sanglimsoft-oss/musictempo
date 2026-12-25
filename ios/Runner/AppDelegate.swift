import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let decoder = FlutterMethodChannel(
      name: "app.musictempo/decoder",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    decoder.setMethodCallHandler { call, result in
      guard call.method == "decode",
        let arguments = call.arguments as? [String: String],
        let source = arguments["source"], let target = arguments["target"]
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          try decodeToWav(source: source, target: target)
          DispatchQueue.main.async { result(nil) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "decode", message: "\(error)", details: nil))
          }
        }
      }
    }
  }
}

/// Decodes an audio file to a 16-bit PCM WAV file with at most two channels.
private func decodeToWav(source: String, target: String) throws {
  let input = try AVAudioFile(forReading: URL(fileURLWithPath: source))
  let format = input.processingFormat
  let channels = min(Int(format.channelCount), 2)
  let url = URL(fileURLWithPath: target)
  FileManager.default.createFile(atPath: target, contents: Data(count: 44))
  let output = try FileHandle(forWritingTo: url)
  defer { output.closeFile() }
  output.seekToEndOfFile()

  let capacity: AVAudioFrameCount = 65536
  guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
    throw CocoaError(.fileReadCorruptFile)
  }
  var size = 0
  // The length of a compressed file is an estimate, so a read may come back empty.
  var ended = false
  while !ended && input.framePosition < input.length {
    try autoreleasepool {
      try input.read(into: buffer, frameCount: capacity)
      if buffer.frameLength == 0 {
        ended = true
        return
      }
      guard let data = buffer.floatChannelData else {
        throw CocoaError(.fileReadCorruptFile)
      }
      let frames = Int(buffer.frameLength)
      var pcm = [Int16](repeating: 0, count: frames * channels)
      for channel in 0..<channels {
        for frame in 0..<frames {
          let value = max(-32768, min(32767, data[channel][frame] * 32768))
          pcm[frame * channels + channel] = Int16(value).littleEndian
        }
      }
      let bytes = pcm.withUnsafeBufferPointer { Data(buffer: $0) }
      output.write(bytes)
      size += bytes.count
    }
  }
  guard size > 0 else { throw CocoaError(.fileReadCorruptFile) }

  var header = Data()
  func text(_ value: String) { header.append(contentsOf: Array(value.utf8)) }
  func u16(_ value: Int) {
    var v = UInt16(value).littleEndian
    withUnsafeBytes(of: &v) { header.append(contentsOf: $0) }
  }
  func u32(_ value: Int) {
    var v = UInt32(value).littleEndian
    withUnsafeBytes(of: &v) { header.append(contentsOf: $0) }
  }
  let rate = Int(format.sampleRate)
  text("RIFF")
  u32(36 + size)
  text("WAVE")
  text("fmt ")
  u32(16)
  u16(1)
  u16(channels)
  u32(rate)
  u32(rate * channels * 2)
  u16(channels * 2)
  u16(16)
  text("data")
  u32(size)
  output.seek(toFileOffset: 0)
  output.write(header)
}
