import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import 'messages.g.dart';
import 'stack_trace_parser.dart';
import 'version.dart';

/// Severity of an event or breadcrumb.
enum UpwatchLevel { fatal, error, warning, info, debug }

/// Turns Dart errors into protocol events (§7.4.4). Pure: no platform calls.
class EventBuilder {
  EventBuilder({
    required this.os,
    required this.inAppInclude,
    this.inAppExclude = const [],
    Map<String, Object?>? flutterContext,
  }) : flutterContext = flutterContext ?? defaultFlutterContext();

  /// `android` or `ios`.
  final String os;
  final List<String> inAppInclude;
  final List<String> inAppExclude;
  final Map<String, Object?> flutterContext;

  DartEvent exception(
    Object error,
    StackTrace? stackTrace, {
    required String mechanism,
    required bool handled,
    Map<String, Object?> mechanismData = const {},
    UpwatchLevel level = UpwatchLevel.error,
  }) {
    final parsed = parseStackTrace(
      (stackTrace ?? StackTrace.empty).toString(),
      os: os,
      inAppInclude: inAppInclude,
      inAppExclude: inAppExclude,
    );
    return _event(level)
      ..exception = DartException(
        type: _typeOf(error),
        mechanismType: mechanism,
        handled: handled,
        mechanismData: Map.of(mechanismData),
        frames: parsed.frames,
      )
      ..exception!.value = _describe(error)
      ..debugImage = parsed.debugImage;
  }

  DartEvent message(String message, {UpwatchLevel level = UpwatchLevel.info}) => _event(level)..message = message;

  /// An error that reached an isolate's error listener: only its text is known.
  DartEvent isolateError(String error, String stackTrace, {required String isolate}) {
    final parsed = parseStackTrace(stackTrace, os: os, inAppInclude: inAppInclude, inAppExclude: inAppExclude);
    final type = RegExp(r'^([A-Za-z_$][\w$]*)(?::|$)').firstMatch(error)?.group(1) ?? 'Error';
    return _event(UpwatchLevel.error)
      ..exception = DartException(
        type: type,
        mechanismType: 'dart_error',
        handled: false,
        mechanismData: {'source': 'isolate', 'isolate': isolate},
        frames: parsed.frames,
      )
      ..exception!.value = error
      ..debugImage = parsed.debugImage;
  }

  DartEvent _event(UpwatchLevel level) => DartEvent(
        level: level.name,
        inAppIncludes: List.of(inAppInclude),
        flutterContext: Map.of(flutterContext),
      );

  static String _typeOf(Object error) {
    try {
      return error.runtimeType.toString();
    } catch (_) {
      return 'Object';
    }
  }

  static String? _describe(Object error) {
    try {
      return error.toString();
    } catch (_) {
      return null;
    }
  }
}

class _UpwatchObfuscationProbe {}

/// `contexts.flutter` (protocol §7.10).
Map<String, Object?> defaultFlutterContext() => {
      'dart_version': dartVersion(),
      'compile_mode': kReleaseMode
          ? 'release'
          : kProfileMode
              ? 'profile'
              : 'debug',
      'obfuscated': isObfuscated(),
      'package_version': packageVersion,
    };

/// `true` in builds made with `--obfuscate`: class names are renamed at runtime.
bool isObfuscated() => _UpwatchObfuscationProbe().runtimeType.toString() != '_UpwatchObfuscationProbe';

/// `3.14.0` from `Platform.version` (`3.14.0 (stable) (…) on "android_arm64"`).
String? dartVersion() {
  try {
    return Platform.version.split(' ').first;
  } catch (_) {
    return null;
  }
}
