import 'messages.g.dart';

/// One throwable of a printed Java stack trace.
class JavaThrowable {
  JavaThrowable(this.type, this.message, this.relation, this.parent);

  final String type;
  String? message;

  /// `cause` or `suppressed`, seen from [parent].
  final String relation;

  /// Index in the list of throwables; `null` for the first one.
  final int? parent;
  final List<DartFrame> frames = [];
}

final RegExp _header = RegExp(r'^([\p{L}_$][\p{L}\p{N}_$.]*)(?:: (.*))?$', unicode: true);
final RegExp _frame = RegExp(r'^at (.+)\.([^.()]+)\((.*)\)$');
final RegExp _more = RegExp(r'^\.\.\. (\d+) more$');
final RegExp _source = RegExp(r'^(.*?)(?::(\d+))?$');

/// Reads the text of `Throwable.printStackTrace()` (what Flutter's Android side puts into
/// `PlatformException.stacktrace`), with its causes and suppressed exceptions. Returns an empty list
/// when [text] is something else.
List<JavaThrowable> parseJavaStackTrace(String text) {
  final all = <JavaThrowable>[];
  // The throwables a "Caused by:" at an indentation belongs to: the last one printed there.
  final open = <int, int>{};
  JavaThrowable? current;

  JavaThrowable? start(String header, String relation, int? parent, int indent) {
    final m = _header.firstMatch(header);
    if (m == null) return null;
    final t = JavaThrowable(m.group(1)!, m.group(2), relation, parent);
    all.add(t);
    open.removeWhere((i, _) => i > indent);
    open[indent] = all.length - 1;
    return t;
  }

  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final indent = raw.length - raw.trimLeft().length;
    if (current == null) {
      current = start(line, 'cause', null, indent);
      if (current == null) return const [];
      continue;
    }
    if (line.startsWith('Caused by: ')) {
      final parent = open[indent];
      current = parent == null ? current : start(line.substring(11), 'cause', parent, indent) ?? current;
      continue;
    }
    if (line.startsWith('Suppressed: ')) {
      // printed one level deeper than the exception that has it
      final outer = open.keys.where((i) => i < indent);
      final parent = outer.isEmpty ? null : open[outer.reduce((a, b) => a > b ? a : b)];
      current = parent == null ? current : start(line.substring(12), 'suppressed', parent, indent) ?? current;
      continue;
    }
    final more = _more.firstMatch(line);
    if (more != null) {
      // the rest is the same as in the enclosing trace; send it in full (EXC-3)
      final enclosing = current.parent == null ? null : all[current.parent!].frames;
      final count = int.tryParse(more.group(1)!) ?? 0;
      if (enclosing != null && count <= enclosing.length) {
        current.frames.addAll(enclosing.sublist(enclosing.length - count));
      }
      continue;
    }
    final f = _frame.firstMatch(line);
    if (f != null) {
      current.frames.add(_javaFrame(f.group(1)!, f.group(2)!, f.group(3)!));
    } else if (current.frames.isEmpty) {
      current.message = '${current.message ?? ''}\n$line'; // a message with several lines
    }
  }
  return all.any((t) => t.frames.isNotEmpty) ? all : const [];
}

DartFrame _javaFrame(String module, String function, String location) {
  final frame = DartFrame(function: function)
    ..platform = 'java'
    ..module = module;
  if (location == 'Native Method') return frame;
  final m = _source.firstMatch(location)!;
  final file = m.group(1)!;
  if (file.isNotEmpty && file != 'Unknown Source') frame.filename = file;
  final line = int.tryParse(m.group(2) ?? '');
  if (line == 0) {
    frame.linenoZero = true; // §27.1
  } else {
    frame.lineno = line;
  }
  return frame;
}
