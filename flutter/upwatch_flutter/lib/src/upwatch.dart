import 'dart:async';
import 'dart:io' show Platform;
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'event_builder.dart';
import 'messages.g.dart';
import 'stack_trace_parser.dart';

/// Kind of a breadcrumb; drives how the dashboard shows it.
enum UpwatchBreadcrumbType { defaultType, navigation, http, user, lifecycle, system, log, error }

/// The user of the app, as the app identifies them. Sent exactly as set.
class UpwatchUser {
  const UpwatchUser({this.id, this.email, this.username, this.data});

  final String? id;
  final String? email;
  final String? username;
  final Map<String, Object?>? data;
}

/// Upwatch for Flutter apps.
///
/// The native Upwatch SDK of each OS does the work: it starts from the app's
/// `AndroidManifest.xml` meta-data / `Info.plist` keys, catches native crashes, tracks sessions and
/// sends everything. This class reports Dart errors to it and forwards user, tags and breadcrumbs.
///
/// ```dart
/// Future<void> main() async {
///   await Upwatch.init();
///   runApp(const MyApp());
/// }
/// ```
///
/// Every method is safe to call before [init] or when the SDK is off (it does nothing) and never
/// throws.
class Upwatch {
  Upwatch._();

  static const String flutterErrorIntegration = 'flutter_error';
  static const String dartErrorIntegration = 'dart_error';
  static const String navigatorObserverIntegration = 'navigator_observer';

  static UpwatchHostApi _api = UpwatchHostApi();
  static EventBuilder? _builder;
  static final Set<String> _integrations = {};
  static bool _initialized = false;
  static bool _debug = false;

  /// For tests: replaces the native bridge.
  @visibleForTesting
  static set hostApi(UpwatchHostApi api) => _api = api;

  /// For tests: forgets [init].
  @visibleForTesting
  static void reset() {
    _builder = null;
    _integrations.clear();
    _initialized = false;
  }

  /// `true` after [init] when the native SDK is running.
  static bool get isEnabled => _builder != null;

  /// Connects to the native SDK and installs the Dart error hooks.
  ///
  /// - [inAppPackages]: the Dart packages of the app's own code. Defaults to the package of
  ///   `main()` (read from the stack trace; not available in `--split-debug-info` builds, where
  ///   every package except Dart, Flutter and this one counts as the app's).
  /// - [inAppExcludes]: packages that are never the app's code.
  /// - [captureFlutterErrors]: report errors Flutter catches while building, laying out and
  ///   painting widgets (`FlutterError.onError`).
  /// - [captureUncaughtErrors]: report uncaught asynchronous errors
  ///   (`PlatformDispatcher.onError`).
  static Future<void> init({
    List<String>? inAppPackages,
    List<String> inAppExcludes = const [],
    bool captureFlutterErrors = true,
    bool captureUncaughtErrors = true,
    bool debug = false,
  }) async {
    if (_initialized) return;
    _initialized = true;
    _debug = debug;
    WidgetsFlutterBinding.ensureInitialized();
    final appPackage = appPackageFromStackTrace(StackTrace.current.toString());
    if (!await _call(() => _api.isEnabled(), false)) {
      _log('the native SDK is not running: add the DSN to AndroidManifest.xml / Info.plist');
      return;
    }
    _builder = EventBuilder(
      os: Platform.isAndroid ? 'android' : 'ios',
      inAppInclude: inAppPackages ?? [?appPackage],
      inAppExclude: inAppExcludes,
    );
    if (captureFlutterErrors && await _enable(flutterErrorIntegration)) _hookFlutterErrors();
    if (captureUncaughtErrors && await _enable(dartErrorIntegration)) _hookPlatformDispatcher();
    await _enable(navigatorObserverIntegration);
    _log('started (in-app packages: ${_builder!.inAppInclude})');
  }

  static Future<bool> _enable(String name) async {
    if (!await _call(() => _api.isIntegrationEnabled(name), false)) {
      _log('integration $name is disabled');
      return false;
    }
    await _call(() => _api.addExternalIntegration(name), null);
    _integrations.add(name);
    return true;
  }

  static bool isIntegrationOn(String name) => _integrations.contains(name);

  static void _hookFlutterErrors() {
    final previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (!details.silent) {
        String? context;
        try {
          context = details.context?.toDescription();
        } catch (_) {}
        _capture(
          (b) => b.exception(
            details.exception,
            details.stack,
            mechanism: 'flutter_error',
            handled: false,
            mechanismData: {
              'library': ?details.library,
              'context': ?context,
              'isolate': _isolateName(),
            },
          ),
        );
      }
      (previous ?? FlutterError.presentError)(details);
    };
  }

  static void _hookPlatformDispatcher() {
    final dispatcher = PlatformDispatcher.instance;
    final previous = dispatcher.onError;
    dispatcher.onError = (Object error, StackTrace stack) {
      _captureUnhandled(error, stack, 'platform_dispatcher');
      return previous?.call(error, stack) ?? false;
    };
  }

  /// Use as the error handler of `runZonedGuarded` to report errors of a guarded zone.
  static void zoneErrorHandler(Object error, StackTrace stack) => _captureUnhandled(error, stack, 'zone');

  /// Reports uncaught errors of another isolate. Call it with each isolate the app spawns.
  static void watchIsolate(Isolate isolate, {String? name}) {
    final port = RawReceivePort((Object? message) {
      if (message is List && message.length == 2) {
        _capture((b) => b.isolateError('${message[0]}', '${message[1]}', isolate: name ?? isolate.debugName ?? 'isolate'));
      }
    });
    isolate.addErrorListener(port.sendPort);
  }

  static void _captureUnhandled(Object error, StackTrace stack, String source) {
    _capture(
      (b) => b.exception(
        error,
        stack,
        mechanism: 'dart_error',
        handled: false,
        mechanismData: {'source': source, 'isolate': _isolateName()},
      ),
    );
  }

  static String _isolateName() => Isolate.current.debugName ?? 'main';

  static Future<String?> _capture(DartEvent Function(EventBuilder) build) async {
    final builder = _builder;
    if (builder == null) return null;
    final DartEvent event;
    try {
      event = build(builder);
    } catch (e) {
      _log('could not build an event: $e');
      return null;
    }
    return _call(() => _api.captureEvent(event), null);
  }

  // ---- capture ----------------------------------------------------------------------------------

  /// Reports a caught error. Returns the event id, or `null` if it was not stored.
  static Future<String?> captureException(
    Object error, {
    StackTrace? stackTrace,
    UpwatchLevel level = UpwatchLevel.error,
  }) =>
      _capture(
        (b) => b.exception(
          error,
          stackTrace ?? StackTrace.current,
          mechanism: 'capture',
          handled: true,
          level: level,
        ),
      );

  /// Reports a message. Returns the event id, or `null` if it was not stored.
  static Future<String?> captureMessage(String message, {UpwatchLevel level = UpwatchLevel.info}) =>
      _capture((b) => b.message(message, level: level));

  // ---- scope ------------------------------------------------------------------------------------

  /// Sets (or with `null` clears) the user attached to all following events, Dart and native.
  static Future<void> setUser(UpwatchUser? user) => _ifEnabled(
        () => _api.setUser(
          user == null
              ? null
              : (DartUser()
                ..id = user.id
                ..email = user.email
                ..username = user.username
                ..data = user.data),
        ),
      );

  static Future<void> setTag(String key, String value) => _ifEnabled(() => _api.setTag(key, value));

  static Future<void> removeTag(String key) => _ifEnabled(() => _api.removeTag(key));

  static Future<void> setExtra(String key, Object? value) => _ifEnabled(() => _api.setExtra(key, value));

  static Future<void> removeExtra(String key) => _ifEnabled(() => _api.removeExtra(key));

  /// Adds a custom context object (e.g. `{'items': 3}` as `cart`); `null` removes it.
  static Future<void> setContext(String name, Map<String, Object?>? value) =>
      _ifEnabled(() => _api.setContext(name, value));

  /// Sets the current screen (set automatically by [UpwatchNavigatorObserver]).
  static Future<void> setScreen(String? name) => _ifEnabled(() => _api.setScreen(name));

  static Future<void> addBreadcrumb(
    String? message, {
    String? category,
    UpwatchBreadcrumbType type = UpwatchBreadcrumbType.defaultType,
    UpwatchLevel level = UpwatchLevel.info,
    Map<String, Object?>? data,
  }) =>
      _ifEnabled(
        () => _api.addBreadcrumb(
          DartBreadcrumb(
            type: type == UpwatchBreadcrumbType.defaultType ? 'default' : type.name,
            level: level.name,
            timestampMillis: DateTime.now().millisecondsSinceEpoch,
          )
            ..message = message
            ..category = category
            ..data = data,
        ),
      );

  /// Records the user's consent when the SDK is set to require it (`require_consent`).
  static Future<void> setConsent(bool granted) => _ifEnabled(() => _api.setConsent(granted));

  /// Sends stored events now; waits at most [timeout].
  static Future<bool> flush({Duration timeout = const Duration(seconds: 5)}) async =>
      isEnabled && await _call(() => _api.flush(timeout.inMilliseconds), false);

  /// Random id of this installation, attached to every event.
  static Future<String?> installId() async => isEnabled ? _call(() => _api.installId(), null) : null;

  // ---- helpers ----------------------------------------------------------------------------------

  static Future<void> _ifEnabled(Future<void> Function() call) async {
    if (isEnabled) await _call(call, null);
  }

  static Future<T> _call<T>(Future<T> Function() call, T fallback) async {
    try {
      return await call();
    } catch (e) {
      _log('native call failed: $e');
      return fallback;
    }
  }

  static void _log(String message) {
    if (_debug) debugPrint('[Upwatch] $message');
  }
}

/// Navigation breadcrumbs and the current screen from route changes. Add it to
/// `MaterialApp.navigatorObservers` (or `CupertinoApp`, or a `Navigator`). Routes without a name
/// (`RouteSettings.name`) are ignored.
class UpwatchNavigatorObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed(previousRoute, route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed(route, previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _changed(oldRoute, newRoute);

  void _changed(Route<dynamic>? from, Route<dynamic>? to) {
    if (!Upwatch.isIntegrationOn(Upwatch.navigatorObserverIntegration)) return;
    final toName = to?.settings.name;
    if (toName == null) return;
    final fromName = from?.settings.name;
    Upwatch.addBreadcrumb(
      null,
      category: 'navigation',
      type: UpwatchBreadcrumbType.navigation,
      data: {'from': fromName, 'to': toName},
    );
    Upwatch.setScreen(toName);
  }
}
