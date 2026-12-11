import Flutter
import UIKit
@_spi(Hybrid) import Upwatch

/// iOS side of upwatch_flutter. Starts the Upwatch iOS SDK from the app's Info.plist (`UpwatchDSN`
/// and friends) when the plugin registers, unless the app started it itself, and records Flutter as
/// the framework. Forwards the Dart side's calls to the SDK.
public class UpwatchFlutterPlugin: NSObject, FlutterPlugin, UpwatchHostApi {
    /// Version of upwatch_flutter; `test/version_test.dart` keeps it equal to pubspec.yaml.
    static let packageVersion = "0.1.0"

    public static func register(with registrar: FlutterPluginRegistrar) {
        UpwatchSDK.startForFramework("flutter", version: packageVersion)
        UpwatchHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: UpwatchFlutterPlugin())
    }

    func isEnabled() throws -> Bool { UpwatchSDK.isEnabled }

    func isIntegrationEnabled(name: String) throws -> Bool { UpwatchSDK.isIntegrationEnabled(name) }

    func addExternalIntegration(name: String) throws { UpwatchSDK.addExternalIntegration(name) }

    func captureEvent(event: DartEvent) throws -> String? { UpwatchSDK.capture(event: DartEvents.event(event)) }

    func setUser(user: DartUser?) throws {
        UpwatchSDK.setUser(user.map { User(id: $0.id, email: $0.email, username: $0.username, data: DartEvents.map($0.data)) })
    }

    func setTag(key: String, value: String) throws { UpwatchSDK.setTag(value, forKey: key) }

    func removeTag(key: String) throws { UpwatchSDK.removeTag(forKey: key) }

    func setExtra(key: String, value: Any?) throws { UpwatchSDK.setExtra(DartEvents.value(value), forKey: key) }

    func removeExtra(key: String) throws { UpwatchSDK.removeExtra(forKey: key) }

    func setContext(name: String, value: [String: Any?]?) throws {
        UpwatchSDK.setContext(value.map { DartEvents.map($0) }, forKey: name)
    }

    func setScreen(name: String?) throws { UpwatchSDK.setScreen(name) }

    func addBreadcrumb(breadcrumb: DartBreadcrumb) throws { UpwatchSDK.addBreadcrumb(DartEvents.breadcrumb(breadcrumb)) }

    func setConsent(granted: Bool) throws { UpwatchSDK.setConsent(granted) }

    func flush(timeoutMillis: Int64) async throws -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: UpwatchSDK.flush(timeout: TimeInterval(timeoutMillis) / 1000))
            }
        }
    }

    func installId() throws -> String? { UpwatchSDK.installId }
}

/// Turns the Dart side's messages into Upwatch SDK objects.
enum DartEvents {
    static func level(_ name: String) -> Level { Level.allCases.first { $0.name == name } ?? .error }

    static func value(_ v: Any?) -> Any? {
        guard let v = v, !(v is NSNull) else { return nil }
        return v
    }

    static func map(_ m: [String: Any?]?) -> [String: Any] {
        (m ?? [:]).compactMapValues { value($0) }
    }

    static func address(_ hex: String?) -> UInt64? {
        guard let hex = hex else { return nil }
        let digits = hex.hasPrefix("0x") || hex.hasPrefix("0X") ? String(hex.dropFirst(2)) : hex
        return UInt64(digits, radix: 16)
    }

    static func event(_ d: DartEvent) -> Event {
        let event = Event()
        event.platform = "dart"
        event.level = level(d.level)
        if let message = d.message { event.message = Message(formatted: message) }
        if let x = d.exception {
            let frames: [StackFrame] = x.frames.map { f in
                let frame = StackFrame(function: f.function, package: f.packageName,
                                       instructionAddress: address(f.instructionAddr), inApp: f.inApp)
                frame.absPath = f.absPath
                frame.filename = f.filename
                frame.lineno = f.lineno.map { Int($0) }
                frame.colno = f.colno.map { Int($0) }
                return frame
            }
            event.exceptions = [ExceptionValue(type: x.type, value: x.value,
                                               mechanism: Mechanism(type: x.mechanismType, handled: x.handled,
                                                                    data: map(x.mechanismData)),
                                               frames: frames)]
        }
        if let i = d.debugImage {
            event.debugImages = [DebugImage(type: "dart_symbols", codeId: i.codeId, codeFile: i.codeFile,
                                            imageAddress: address(i.imageAddr), arch: i.arch)]
        }
        event.inAppIncludes = d.inAppIncludes
        let flutter = map(d.flutterContext)
        if !flutter.isEmpty { event.contexts["flutter"] = flutter }
        return event
    }

    static func breadcrumb(_ b: DartBreadcrumb) -> Breadcrumb {
        Breadcrumb(message: b.message, category: b.category,
                   type: BreadcrumbType.allCases.first { $0.name == b.type } ?? .default,
                   level: level(b.level), data: map(b.data),
                   timestamp: Date(timeIntervalSince1970: TimeInterval(b.timestampMillis) / 1000))
    }
}
