import 'messages.g.dart';

/// A parsed Dart stack trace: frames (innermost first) and, for a non-symbolic trace, the
/// `dart_symbols` image of the build (protocol §7.4.4, DBG-5).
class ParsedStackTrace {
  ParsedStackTrace(this.frames, {this.debugImage, this.symbolic = true});

  final List<DartFrame> frames;
  final DartDebugImage? debugImage;

  /// `false` for traces of `--split-debug-info` builds (addresses only).
  final bool symbolic;
}

/// This package, whose frames are removed from the traces it takes itself.
const String _ownPackage = 'upwatch_flutter';

/// Frames of this package on top of a trace it takes itself, when frames are only addresses and
/// cannot be told apart. `Upwatch.captureException` reads `StackTrace.current` directly and is never
/// inlined, so it is one (tool/check_own_frames.sh tests it). Called through a tear-off it is two; the
/// second one stays.
const int _ownFrames = 1;

/// Packages that are never the app's own code (protocol INAPP-5).
const Set<String> _notInAppPackages = {'flutter', 'flutter_test', _ownPackage};

/// Decides `in_app` for a Dart package, with the rules of protocol INAPP-5.
bool? isInApp(String? package, List<String> include, List<String> exclude) {
  if (package == null) return null;
  if (exclude.contains(package)) return false;
  if (include.contains(package)) return true;
  if (package.startsWith('dart:') || _notInAppPackages.contains(package)) return false;
  return include.isEmpty;
}

final RegExp _symbolicFrame = RegExp(r'^#\d+\s+(.+?)\s+\((.+)\)$');
final RegExp _location = RegExp(r'^(.+?):(\d+)(?::(\d+))?$');
final RegExp _addressFrame = RegExp(r'^#\d+\s+abs\s+([0-9a-fA-F]+)(?:\s|$)');
final RegExp _buildId = RegExp(r"^build_id:\s*'([0-9a-fA-F]+)'");
final RegExp _dsoBase = RegExp(r'^isolate_dso_base:\s*([0-9a-fA-F]+)');
final RegExp _osArch = RegExp(r'^os:\s*(\S+)\s+arch:\s*(\S+)');

/// Parses the text of a Dart [StackTrace].
///
/// [os] is the platform the trace comes from (`android` or `ios`); it names the binary of
/// non-symbolic frames (`libapp.so` or `App`) when the header does not. [ownTrace]: this package took
/// the trace; its frames on top are removed.
ParsedStackTrace parseStackTrace(
  String text, {
  required String os,
  List<String> inAppInclude = const [],
  List<String> inAppExclude = const [],
  bool ownTrace = false,
}) {
  final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);
  final symbolicFrames = <DartFrame>[];
  final addressFrames = <DartFrame>[];
  String? buildId;
  String? dsoBase;
  String? arch;
  var traceOs = os;

  for (final line in lines) {
    if (line == '<asynchronous suspension>') continue;
    final address = _addressFrame.firstMatch(line);
    if (address != null) {
      addressFrames.add(DartFrame(function: '<unknown>')
        ..instructionAddr = '0x${_trimHex(address.group(1)!)}');
      continue;
    }
    final symbolic = _symbolicFrame.firstMatch(line);
    if (symbolic != null) {
      symbolicFrames.add(_symbolicFrameFrom(symbolic.group(1)!, symbolic.group(2)!, inAppInclude, inAppExclude));
      continue;
    }
    // Header of a non-symbolic trace; repeated before each part of an async trace.
    final b = _buildId.firstMatch(line);
    if (b != null) {
      buildId ??= b.group(1)!.toLowerCase();
      continue;
    }
    final d = _dsoBase.firstMatch(line);
    if (d != null) {
      dsoBase ??= _trimHex(d.group(1)!);
      continue;
    }
    final oa = _osArch.firstMatch(line);
    if (oa != null) {
      traceOs = oa.group(1)!;
      arch ??= oa.group(2)!;
    }
  }

  if (addressFrames.isEmpty) {
    return ParsedStackTrace(
      ownTrace ? symbolicFrames.skipWhile((f) => f.packageName == _ownPackage).toList() : symbolicFrames,
    );
  }
  if (ownTrace) addressFrames.removeRange(0, _ownFrames);

  final codeFile = traceOs == 'android' ? 'libapp.so' : 'App';
  for (final f in addressFrames) {
    f.packageName = codeFile;
  }
  DartDebugImage? image;
  if (buildId != null && dsoBase != null) {
    image = DartDebugImage(codeId: buildId, imageAddr: '0x$dsoBase')
      ..codeFile = codeFile
      ..arch = arch;
  }
  return ParsedStackTrace(addressFrames, debugImage: image, symbolic: false);
}

DartFrame _symbolicFrameFrom(String function, String location, List<String> include, List<String> exclude) {
  final frame = DartFrame(function: function);
  var uri = location;
  final m = _location.firstMatch(location);
  if (m != null) {
    uri = m.group(1)!;
    frame.lineno = int.tryParse(m.group(2)!);
    final col = m.group(3);
    if (col != null) frame.colno = int.tryParse(col);
  }
  if (uri.startsWith('package:')) {
    final rest = uri.substring('package:'.length);
    frame.packageName = rest.split('/').first;
    frame.absPath = uri;
  } else if (uri.startsWith('dart:')) {
    // dart:async/zone.dart, dart:core-patch/errors_patch.dart
    final library = uri.split('/').first;
    frame.packageName = library.endsWith('-patch') ? library.substring(0, library.length - 6) : library;
    frame.absPath = uri;
  } else if (uri.startsWith('org-dartlang-sdk:')) {
    final i = uri.indexOf('/lib/');
    final lib = i >= 0 ? uri.substring(i + 5).split('/').first : 'sdk';
    frame.packageName = 'dart:$lib';
    frame.absPath = 'dart:$lib/${uri.split('/').last}';
  } else {
    // file:///Users/…/main.dart: send the file name only, never the developer's paths.
    final name = uri.split('/').last;
    frame.packageName = name;
    frame.absPath = name;
  }
  frame.filename = frame.absPath!.split('/').last;
  frame.inApp = isInApp(frame.packageName, include, exclude);
  return frame;
}

String _trimHex(String hex) {
  final t = hex.toLowerCase().replaceFirst(RegExp(r'^0+'), '');
  return t.isEmpty ? '0' : t;
}

/// The app's own Dart package, read from a symbolic stack trace of the app's start (the first
/// `package:` frame that is not Flutter or this package). `null` in non-symbolic builds.
String? appPackageFromStackTrace(String text) {
  for (final line in text.split('\n')) {
    final m = _symbolicFrame.firstMatch(line.trim());
    if (m == null) continue;
    final location = m.group(2)!;
    if (!location.startsWith('package:')) continue;
    final package = location.substring('package:'.length).split('/').first;
    if (!_notInAppPackages.contains(package)) return package;
  }
  return null;
}
