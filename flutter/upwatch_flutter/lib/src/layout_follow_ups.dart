/// Tells the consequences of a broken layout from the error that broke it.
///
/// When `performLayout` of one widget throws, Flutter reports that error and then one
/// "RenderBox was not laid out" for every widget around it, again with every frame that is drawn.
/// Those errors say nothing new and contain only Flutter's frames.
class LayoutFollowUps {
  LayoutFollowUps({DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// How long after the last error of a broken layout the next one still belongs to it.
  static const Duration burst = Duration(seconds: 5);
  static const int _maxBoxes = 200;
  static const String _library = 'rendering library';

  /// The error of `RenderBox.size`, and in debug builds the asserts for the same.
  static final RegExp _notLaidOut = RegExp(
    r'RenderBox was not laid out: (\S+#[0-9a-f]{5})?|package:flutter/src/rendering/[^]*hasSize\W+is not true',
  );

  final DateTime Function() _now;
  DateTime? _last;
  final Set<String> _boxes = {};

  /// Follow-ups since the last reported error.
  int count = 0;

  /// Whether an error of `FlutterError.onError` is only a consequence of one before it. Only errors
  /// of the rendering library can be; a "not laid out" without an earlier error is not one.
  bool isFollowUp(Object exception, String? library) {
    if (library != _library) return false;
    final now = _now();
    final m = exception is Error ? _notLaidOut.firstMatch(_text(exception)) : null;
    if (m == null) {
      _last = now;
      count = 0;
      return false;
    }
    final box = m.group(1);
    final last = _last;
    final followUp = (last != null && now.difference(last) <= burst) || _boxes.contains(box);
    _last = now;
    if (box != null && _boxes.length < _maxBoxes) _boxes.add(box);
    count = followUp ? count + 1 : 0;
    return followUp;
  }

  static String _text(Object error) {
    try {
      return error.toString();
    } catch (_) {
      return '';
    }
  }
}
