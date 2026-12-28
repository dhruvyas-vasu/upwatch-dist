import 'dart:typed_data';

/// Turns app data into values the platform channel can carry (null, bool, int, double, String, List,
/// Map with String keys). The channel refuses a whole message for one value it does not know, so
/// everything else becomes text. Never throws.
Object? bridgeValue(Object? value) => _Converter().convert(value, 1);

/// [bridgeValue] for a whole map (a context, `user.data`, `breadcrumb.data`, `mechanism.data`).
Map<String, Object?> bridgeMap(Map<Object?, Object?> map) => _Converter().map(map, 0);

/// Maps and lists inside each other; the native SDKs stop there too (protocol §27.5).
const int _maxDepth = 5;

/// Bounds the work for huge or endless iterables; the native SDKs cut the result to size.
const int _maxValues = 10000;
const int _maxText = 8192;

class _Converter {
  final Set<Object> _path = Set.identity();
  int _left = _maxValues;

  Object? convert(Object? value, int depth) {
    _left--;
    try {
      return switch (value) {
        null || bool() || int() || String() => value,
        double() => value.isFinite ? value : '$value',
        DateTime() => value.toUtc().toIso8601String(),
        Enum() => value.name,
        Uint8List() || Int8List() || Uint8ClampedList() || ByteData() => '<${(value as TypedData).lengthInBytes} bytes>',
        ByteBuffer() => '<${value.lengthInBytes} bytes>',
        Map() => depth >= _maxDepth ? '{…}' : map(value, depth),
        Iterable() => depth >= _maxDepth ? '[…]' : _list(value, depth),
        _ => _text(value), // Duration, Uri, BigInt, records, the app's own classes
      };
    } catch (_) {
      return '<unreadable>';
    }
  }

  Map<String, Object?> map(Map<Object?, Object?> map, int depth) {
    final out = <String, Object?>{};
    if (!_path.add(map)) return {'…': '<cycle>'};
    try {
      for (final key in map.keys) {
        if (_left <= 0) break;
        final Object? value;
        try {
          value = map[key];
        } catch (_) {
          continue;
        }
        out[key is String ? key : '${convert(key, _maxDepth)}'] = convert(value, depth + 1);
      }
    } catch (_) {
      // a map that fails while it is read: keep what was read
    }
    _path.remove(map);
    return out;
  }

  Object? _list(Iterable<Object?> list, int depth) {
    if (!_path.add(list)) return '<cycle>';
    final out = <Object?>[];
    try {
      for (final value in list) {
        if (_left <= 0) break;
        out.add(convert(value, depth + 1));
      }
    } catch (_) {
      // e.g. a lazy iterable whose callback throws: keep what was read
    }
    _path.remove(list);
    return out;
  }

  String _text(Object value) {
    final text = value.toString();
    return text.length > _maxText ? text.substring(0, _maxText) : text;
  }
}
