import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let biometricKey = BiometricSecureKey()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BiometricSecureKeyPlugin")
    let channel = FlutterMethodChannel(
      name: "com.vtindex.crm/biometric_keys",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "createKey":
        do {
          result(self.biometricKey.createKey())
        } catch {
          result(FlutterError(code: "BIOMETRIC_KEY_CREATE_FAILED",
                              message: error.localizedDescription, details: nil))
        }
      case "sign":
        guard let args = call.arguments as? [String: Any],
              let message = args["message"] as? String,
              !message.isEmpty else {
          result(FlutterError(code: "INVALID_ARGUMENT",
                              message: "A signing message is required.", details: nil))
          return
        }
        self.biometricKey.sign(
          message: message,
          reason: "Authorize VTIndex secure sign-in"
        ) { outcome in
          DispatchQueue.main.async {
            switch outcome {
            case .success(let signature):
              result(signature)
            case .failure(let error):
              result(FlutterError(code: "BIOMETRIC_SIGN_FAILED",
                                  message: error.localizedDescription, details: nil))
            }
          }
        }
      case "deleteKey":
        self.biometricKey.deleteKey()
        result(true)
      case "isKeyAvailable":
        result(self.biometricKey.isKeyAvailable())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
