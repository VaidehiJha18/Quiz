import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let EVENT_CHANNEL = "exam_proctor/events"
  private let METHOD_CHANNEL = "exam_proctor/control"

  private var eventSink: FlutterEventSink?
  private var examActive = false
  private var privacyOverlay: UIView?

  private func emitViolation(type: String, detail: String = "") {
    guard examActive else { return }
    DispatchQueue.main.async {
      self.eventSink?(["type": type, "detail": detail])
    }
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let eventChannel = FlutterEventChannel(
        name: EVENT_CHANNEL,
        binaryMessenger: controller.binaryMessenger
      )
      eventChannel.setStreamHandler(ProctorStreamHandler(onListen: { [weak self] sink in
        self?.eventSink = sink
      }, onCancel: { [weak self] in
        self?.eventSink = nil
      }))

      let methodChannel = FlutterMethodChannel(
        name: METHOD_CHANNEL,
        binaryMessenger: controller.binaryMessenger
      )
      methodChannel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else { return }
        switch call.method {
        case "enterExamLockdown":
          self.examActive = true
          UIApplication.shared.isIdleTimerDisabled = true
          if UIScreen.main.isCaptured {
            self.emitViolation(type: "screenshot_attempt", detail: "Screen recording or AirPlay mirroring is active")
          }
          result(true)
        case "exitExamLockdown":
          self.examActive = false
          UIApplication.shared.isIdleTimerDisabled = false
          self.removePrivacyBlur()
          result(true)
        case "isGuidedAccessEnabled":
          result(UIAccessibility.isGuidedAccessEnabled)
        default:
          result(false)
        }
      }
    }

    NotificationCenter.default.addObserver(
      forName: UIApplication.userDidTakeScreenshotNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.emitViolation(type: "screenshot_attempt", detail: "Screenshot taken on iPhone/iPad")
    }

    NotificationCenter.default.addObserver(
      forName: UIScreen.capturedDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      if UIScreen.main.isCaptured {
        self?.emitViolation(type: "screenshot_attempt", detail: "Screen recording or mirroring started")
      }
    }

    NotificationCenter.default.addObserver(
      forName: UIApplication.willResignActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      guard let self = self, self.examActive else { return }
      self.addPrivacyBlur()
      self.emitViolation(type: "notification_shade_or_overlay", detail: "Notification Center, banner, or app switcher opened")
    }

    NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.removePrivacyBlur()
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func addPrivacyBlur() {
    guard privacyOverlay == nil, let win = window else { return }
    let blur = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    blur.frame = win.bounds
    blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    win.addSubview(blur)
    privacyOverlay = blur
  }

  private func removePrivacyBlur() {
    privacyOverlay?.removeFromSuperview()
    privacyOverlay = nil
  }
}

class ProctorStreamHandler: NSObject, FlutterStreamHandler {
  private let onListenCallback: (FlutterEventSink?) -> Void
  private let onCancelCallback: () -> Void

  init(onListen: @escaping (FlutterEventSink?) -> Void, onCancel: @escaping () -> Void) {
    self.onListenCallback = onListen
    self.onCancelCallback = onCancel
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    onListenCallback(events)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    onCancelCallback()
    return nil
  }
}