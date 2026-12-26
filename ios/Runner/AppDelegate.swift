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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PlannyFileProtection") {
      FileProtectionChannel.register(with: registrar.messenger())
    }
  }
}

/// Protezione dei file di documenti e scontrini (lib/core/files/file_protection.dart):
/// classe "Complete", cioè leggibili solo mentre il telefono è sbloccato.
enum FileProtectionChannel {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "planny/file_protection", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "protect", let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      do {
        try protect(path)
        result(nil)
      } catch {
        result(FlutterError(code: "protect_failed", message: error.localizedDescription, details: nil))
      }
    }
  }

  /// Protegge il file, o la cartella e tutto quello che contiene.
  static func protect(_ path: String) throws {
    let manager = FileManager.default
    let complete: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
    var isDirectory: ObjCBool = false
    guard manager.fileExists(atPath: path, isDirectory: &isDirectory) else { return }
    try manager.setAttributes(complete, ofItemAtPath: path)
    guard isDirectory.boolValue, let items = manager.enumerator(atPath: path) else { return }
    for case let item as String in items {
      try manager.setAttributes(complete, ofItemAtPath: (path as NSString).appendingPathComponent(item))
    }
  }
}
