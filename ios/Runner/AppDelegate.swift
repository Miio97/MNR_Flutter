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

    let channel = FlutterMethodChannel(
      name: "mmr/recording_media",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "probeAndThumbnail" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let args = call.arguments as? [String: Any],
        let videoPath = args["videoPath"] as? String,
        !videoPath.isEmpty
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing videoPath", details: nil))
        return
      }
      let thumbnailPath = args["thumbnailPath"] as? String
      let maxWidth = CGFloat((args["maxWidth"] as? Int) ?? 480)

      DispatchQueue.global(qos: .userInitiated).async {
        let fileURL = URL(fileURLWithPath: videoPath)
        guard FileManager.default.fileExists(atPath: videoPath) else {
          DispatchQueue.main.async {
            result(FlutterError(code: "FILE_MISSING", message: "Video file does not exist", details: nil))
          }
          return
        }

        let asset = AVURLAsset(url: fileURL)
        let seconds = CMTimeGetSeconds(asset.duration)
        let durationMs = seconds.isFinite && seconds > 0 ? Int64((seconds * 1000.0).rounded()) : 0
        let videoTracks = asset.tracks(withMediaType: .video)
        let audioTracks = asset.tracks(withMediaType: .audio)
        if durationMs <= 0 && videoTracks.isEmpty && audioTracks.isEmpty {
          DispatchQueue.main.async {
            result(FlutterError(code: "INVALID_VIDEO", message: "Unsupported or corrupted video", details: nil))
          }
          return
        }

        var width = 0
        var height = 0
        if let track = videoTracks.first {
          let transformed = track.naturalSize.applying(track.preferredTransform)
          width = Int(abs(transformed.width).rounded())
          height = Int(abs(transformed.height).rounded())
        }

        var savedThumb: String? = nil
        if let thumbOut = thumbnailPath, !thumbOut.isEmpty, !videoTracks.isEmpty {
          let generator = AVAssetImageGenerator(asset: asset)
          generator.appliesPreferredTrackTransform = true
          if maxWidth > 0 {
            generator.maximumSize = CGSize(width: maxWidth, height: maxWidth)
          }
          let sampleSeconds = seconds.isFinite && seconds > 0 ? min(0.5, seconds / 3.0) : 0.0
          let time = CMTime(seconds: sampleSeconds, preferredTimescale: 600)
          if let cgImage = try? generator.copyCGImage(at: time, actualTime: nil),
             let jpegData = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.82) {
            let thumbURL = URL(fileURLWithPath: thumbOut)
            try? FileManager.default.createDirectory(
              at: thumbURL.deletingLastPathComponent(),
              withIntermediateDirectories: true
            )
            if (try? jpegData.write(to: thumbURL, options: .atomic)) != nil {
              savedThumb = thumbOut
            }
          }
        }

        let payload: [String: Any?] = [
          "durationMs": durationMs,
          "width": width,
          "height": height,
          "thumbnailPath": savedThumb,
        ]
        DispatchQueue.main.async {
          result(payload)
        }
      }
    }
  }
}
