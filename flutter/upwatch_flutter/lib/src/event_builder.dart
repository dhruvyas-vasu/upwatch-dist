import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;

import 'bridge_value.dart';
import 'error_chain.dart';
import 'java_stack_trace.dart';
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
    this.causeOf,
    Map<String, Object?>? flutterContext,
  }) : flutterContext = flutterContext ?? defaultFlutterContext();

  /// `android` or `ios`.
  final String os;
  final List<String> inAppInclude;
  final List<String> inAppExclude;
  final UpwatchCauseOf? causeOf;
  final Map<String, Object?> flutterContext;

  /// [ownTrace]: [stackTrace] was taken by this package ([Upwatch.captureException] without one), so
  /// its first frame is this package's.
  DartEvent exception(
    Object error,
    StackTrace? stackTrace, {
    required String mechanism,
    required bool handled,
    Map<String, Object?> mechanismData = const {},
    UpwatchLevel level = UpwatchLevel.error,
    bool ownTrace = false,
  }) {
    final event = _event(level)..mechanism = DartMechanism(type: mechanism, handled: handled, data: bridgeMap(mechanismData));
    final chain = causeChain(error, stackTrace, causeOf);
    final related = relatedErrors(chain, causeOf);
    for (final (i, e) in chain.indexed) {
      event.exceptions.add(_exception(event, e, ownTrace: ownTrace && i == 0));
    }
    for (final e in related) {
      event.related.add(DartRelatedException(relation: e.relation, parent: e.parent, exception: _exception(event, e)));
    }
    for (final (i, e) in [...chain, ...related].indexed) {
      if (e.error case PlatformException(:final String stacktrace)) _addNativeStack(event, stacktrace, i);
    }
    return event;
  }

  DartException _exception(DartEvent event, ChainedError e, {bool ownTrace = false}) =>
      DartException(type: _typeOf(e.error), frames: _frames(event, _textOf(e.stackTrace), ownTrace: ownTrace))
        ..value = _describe(e.error);

  /// Frames of a Dart stack trace. A trace without any is kept as text.
  List<DartFrame> _frames(DartEvent event, String stackTrace, {bool ownTrace = false}) {
    final parsed = parseStackTrace(
      stackTrace,
      os: os,
      inAppInclude: inAppInclude,
      inAppExclude: inAppExclude,
      ownTrace: ownTrace,
    );
    event.debugImage ??= parsed.debugImage;
    if (parsed.frames.isEmpty && !ownTrace) _addUnparsed(event, stackTrace);
    return parsed.frames;
  }

  /// The stack trace of the platform side of a method channel: Java throwables as related errors
  /// (§27.2, frames as §27.4), anything else as text.
  static void _addNativeStack(DartEvent event, String stacktrace, int parent) {
    final throwables = parseJavaStackTrace(stacktrace);
    if (throwables.isEmpty) return _addUnparsed(event, stacktrace);
    final indices = <int, int>{};
    for (final (i, t) in throwables.indexed) {
      final owner = t.parent == null ? parent : indices[t.parent];
      if (owner == null || event.related.length >= maxErrors) continue;
      indices[i] = event.exceptions.length + event.related.length;
      event.related.add(
        DartRelatedException(
          relation: t.relation,
          parent: owner,
          exception: DartException(type: t.type, frames: t.frames)..value = t.message,
        ),
      );
    }
  }

  static const int _maxUnparsed = 1000;

  static void _addUnparsed(DartEvent event, String stackTrace) {
    final text = stackTrace.trim();
    if (text.isEmpty) return;
    final before = event.extra['unparsed_stack_trace'];
    final all = before == null ? text : '$before\n\n$text';
    event.extra['unparsed_stack_trace'] = all.length > _maxUnparsed ? '${all.substring(0, _maxUnparsed - 1)}…' : all;
  }

  DartEvent message(String message, {UpwatchLevel level = UpwatchLevel.info}) => _event(level)..message = message;

  /// An error that reached an isolate's error listener: only its text is known.
  DartEvent isolateError(String error, String stackTrace, {required String isolate}) {
    final event = _event(UpwatchLevel.error)
      ..mechanism = DartMechanism(type: 'dart_error', handled: false, data: {'source': 'isolate', 'isolate': isolate});
    final type = RegExp(r'^([A-Za-z_$][\w$]*)(?::|$)').firstMatch(error)?.group(1) ?? 'Error';
    event.exceptions.add(DartException(type: type, frames: _frames(event, stackTrace))..value = error);
    return event;
  }

  DartEvent _event(UpwatchLevel level) => DartEvent(
        level: level.name,
        exceptions: [],
        related: [],
        inAppIncludes: List.of(inAppInclude),
        inAppExcludes: List.of(inAppExclude),
        extra: {},
        flutterContext: Map.of(flutterContext),
      );

  static String _textOf(StackTrace? stackTrace) {
    try {
      return (stackTrace ?? StackTrace.empty).toString();
    } catch (_) {
      return '';
    }
  }

  static String _typeOf(Object error) {
    try {
      return error.runtimeType.toString();
    } catch (_) {
      return 'Object';
    }
  }

  static String? _describe(Object error) {
    try {
      final text = error.toString();
      if (error case PlatformException(:final String stacktrace)) {
        // sent on its own, see _addNativeStack
        final end = ', $stacktrace)';
        if (text.endsWith(end)) return '${text.substring(0, text.length - end.length)})';
      }
      return text;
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
