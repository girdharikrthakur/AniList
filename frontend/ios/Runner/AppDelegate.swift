import Flutter
import UIKit
import UserNotifications
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { (registry) in
      GeneratedPluginRegistrant.register(with: registry)
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AniTrackLifecycle") {
      let channel = FlutterMethodChannel(
        name: "com.anitrack/lifecycle",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "isPowerSaveMode":
          result(ProcessInfo.processInfo.isLowPowerModeEnabled)
        case "openNotificationSettings":
          DispatchQueue.main.async {
            let settingsUrlString: String
            if #available(iOS 16.0, *) {
              settingsUrlString = UIApplication.openNotificationSettingsURLString
            } else {
              settingsUrlString = UIApplication.openSettingsURLString
            }
            guard let url = URL(string: settingsUrlString),
                  UIApplication.shared.canOpenURL(url) else {
              result(false)
              return
            }
            UIApplication.shared.open(url, options: [:]) { success in
              result(success)
            }
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
