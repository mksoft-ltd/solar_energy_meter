import AVFoundation
import CoreLocation
import CoreMotion
import Flutter
import QuartzCore

/// Phone sensors for the solar estimate. Nothing is recorded or sent:
///  - orientation: CoreMotion's fused attitude in a North-West-Up world frame
///    (true north when location access allows it, else magnetic north);
///  - brightness: the camera's auto-exposure settings (ISO, shutter time,
///    aperture), which imply how bright the scene is. No frames are kept,
///    shown or saved: the video output exists only because auto-exposure
///    runs while frames flow, and each frame is dropped unread.
/// iOS has no public ambient-light-sensor API, hence the camera.
final class SensorsPlugin: NSObject, FlutterPlugin {
  static let base = "com.froggyeye.solarenergymeter"

  private let orientation = OrientationStream()
  private let brightness = CameraBrightnessStream()

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = SensorsPlugin()
    let methods = FlutterMethodChannel(name: "\(base)/sensors", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: methods)
    FlutterEventChannel(name: "\(base)/orientation", binaryMessenger: registrar.messenger())
      .setStreamHandler(instance.orientation)
    FlutterEventChannel(name: "\(base)/brightness", binaryMessenger: registrar.messenger())
      .setStreamHandler(instance.brightness)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "capabilities":
      let hasCamera =
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
        || AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil
      result([
        "rotation": CMMotionManager().isDeviceMotionAvailable,
        "light": false,
        "lightMaxRange": 0.0,
        "camera": hasCamera,
        "cameraAuth": CameraBrightnessStream.authName(),
      ])
    case "declination":
      // No public World Magnetic Model on iOS; CoreMotion's true-north frame
      // is used instead whenever location access allows it.
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// Rule for both streams: an error is delivered through the event SINK and
/// `onListen` returns nil. A FlutterError *returned* from `onListen` never
/// reaches the Dart stream (Flutter only reports it via
/// FlutterError.reportError), so Dart would wait for ever.
private func sendError(_ events: @escaping FlutterEventSink, _ code: String, _ message: String) {
  DispatchQueue.main.async {
    events(FlutterError(code: code, message: message, details: nil))
  }
}

final class OrientationStream: NSObject, FlutterStreamHandler {
  private let motion = CMMotionManager()

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    guard motion.isDeviceMotionAvailable else {
      sendError(events, "unavailable", "No motion sensors")
      return nil
    }
    let frames = CMMotionManager.availableAttitudeReferenceFrames()
    let status = CLLocationManager().authorizationStatus
    let locationOK = status == .authorizedWhenInUse || status == .authorizedAlways
    let useTrueNorth = locationOK && frames.contains(.xTrueNorthZVertical)
    let frame: CMAttitudeReferenceFrame = useTrueNorth ? .xTrueNorthZVertical : .xMagneticNorthZVertical
    guard frames.contains(frame) else {
      sendError(events, "unavailable", "No compass reference frame")
      return nil
    }
    motion.stopDeviceMotionUpdates()
    motion.deviceMotionUpdateInterval = 1.0 / 15.0
    motion.showsDeviceMovementDisplay = true
    motion.startDeviceMotionUpdates(using: frame, to: .main) { data, _ in
      guard let d = data else { return }
      let r = d.attitude.rotationMatrix
      let accuracy: Int
      switch d.magneticField.accuracy {
      case .uncalibrated: accuracy = 0
      case .low: accuracy = 1
      case .medium: accuracy = 2
      case .high: accuracy = 3
      @unknown default: accuracy = 0
      }
      events([
        "m": [r.m11, r.m12, r.m13, r.m21, r.m22, r.m23, r.m31, r.m32, r.m33],
        "g": [d.gravity.x, d.gravity.y, d.gravity.z],
        "frame": "NWU",
        "north": useTrueNorth ? "true" : "magnetic",
        "accuracy": accuracy,
      ])
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    motion.stopDeviceMotionUpdates()
    return nil
  }
}

final class CameraBrightnessStream: NSObject, FlutterStreamHandler,
  AVCaptureVideoDataOutputSampleBufferDelegate
{
  // Session start/stop (slow, blocking) runs here...
  private let queue = DispatchQueue(label: "com.froggyeye.solarenergymeter.camera")
  // ...and frames arrive here, so neither blocks the other.
  private let frames = DispatchQueue(label: "com.froggyeye.solarenergymeter.camera.frames")
  // Touched only on `queue`.
  private var session: AVCaptureSession?
  // Touched only on `frames`.
  private var lastSent: CFTimeInterval = 0
  // Touched only on the main thread.
  private var sink: FlutterEventSink?

  static func authName() -> String {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: return "granted"
    case .notDetermined: return "notDetermined"
    case .restricted: return "restricted"
    case .denied: return "denied"
    @unknown default: return "denied"
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    let args = arguments as? [String: Any]
    let wanted = (args?["camera"] as? String) == "front" ? "front" : "back"
    sink = events
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      start(wanted)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async {
          guard self.sink != nil else { return }
          if granted {
            self.start(wanted)
          } else {
            self.sink?(FlutterError(code: "denied", message: "Camera access was not allowed", details: nil))
          }
        }
      }
    default:
      // Denied or restricted (Screen Time). Through the sink, see sendError.
      sendError(events, "denied", "Camera access is off")
    }
    return nil
  }

  private func start(_ wanted: String) {
    queue.async {
      self.stopOnQueue()
      let pos: AVCaptureDevice.Position = wanted == "front" ? .front : .back
      guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: pos),
        let input = try? AVCaptureDeviceInput(device: dev)
      else {
        DispatchQueue.main.async {
          self.sink?(FlutterError(code: "unavailable", message: "No camera", details: nil))
        }
        return
      }
      let s = AVCaptureSession()
      s.beginConfiguration()
      if s.canSetSessionPreset(.low) { s.sessionPreset = .low }
      if s.canAddInput(input) { s.addInput(input) }
      let out = AVCaptureVideoDataOutput()
      out.alwaysDiscardsLateVideoFrames = true
      out.setSampleBufferDelegate(self, queue: self.frames)
      if s.canAddOutput(out) { s.addOutput(out) }
      s.commitConfiguration()
      if (try? dev.lockForConfiguration()) != nil {
        if dev.isExposureModeSupported(.continuousAutoExposure) {
          dev.exposureMode = .continuousAutoExposure
        }
        // Only 4 readings a second are used: run at 10 fps, not the format's
        // ~30, so auto-exposure still converges but the camera works a third
        // as hard. Only when the format allows it (setting an unsupported
        // duration raises an Objective-C exception).
        let tenFps = CMTime(value: 1, timescale: 10)
        let supported = dev.activeFormat.videoSupportedFrameRateRanges.contains {
          $0.minFrameRate <= 10 && 10 <= $0.maxFrameRate
        }
        if supported {
          dev.activeVideoMinFrameDuration = tenFps
          dev.activeVideoMaxFrameDuration = tenFps
        }
        dev.unlockForConfiguration()
      }
      self.session = s
      s.startRunning()
    }
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
  ) {
    // The frame itself is never read. Only the exposure settings are sent,
    // four times a second. The device comes from the connection, so nothing
    // here is shared with the session queue.
    let now = CACurrentMediaTime()
    guard now - lastSent >= 0.25,
      let dev = (connection.inputPorts.first?.input as? AVCaptureDeviceInput)?.device
    else { return }
    lastSent = now
    let position = dev.position == .front ? "front" : "back"
    let format = dev.activeFormat
    let payload: [String: Any] = [
      "kind": "camera",
      "position": position,
      "iso": Double(dev.iso),
      "t": CMTimeGetSeconds(dev.exposureDuration),
      "n": Double(dev.lensAperture),
      "minIso": Double(format.minISO),
      "minT": CMTimeGetSeconds(format.minExposureDuration),
      "offset": Double(dev.exposureTargetOffset),
    ]
    DispatchQueue.main.async { self.sink?(payload) }
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    queue.async { self.stopOnQueue() }
    return nil
  }

  private func stopOnQueue() {
    session?.stopRunning()
    session = nil
  }
}
