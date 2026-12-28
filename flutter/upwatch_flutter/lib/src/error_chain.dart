import 'dart:async';

/// Names the cause of an app's own exception, see `Upwatch.init(causeOf:)`.
typedef UpwatchCauseOf = Object? Function(Object error);

/// An error of an event with its stack trace.
class ChainedError {
  ChainedError(this.error, this.stackTrace);

  final Object error;
  final StackTrace? stackTrace;
}

/// An error next to the cause chain (protocol §27.2).
class RelatedError extends ChainedError {
  RelatedError(super.error, super.stackTrace, this.relation, this.parent);

  /// `aggregate` or `cause`.
  final String relation;

  /// Index in the chain followed by the related errors.
  final int parent;
}

/// Longest cause chain and most related errors of an event (EXC-1, REL-1).
const int maxErrors = 10;

/// [error] and its causes: what an [AsyncError] wraps, and what [causeOf] names. Stops at cycles.
List<ChainedError> causeChain(Object error, StackTrace? stackTrace, UpwatchCauseOf? causeOf) {
  final chain = [ChainedError(error, stackTrace)];
  final seen = Set<Object>.identity()..add(error);
  while (chain.length < maxErrors) {
    final cause = _causeOf(chain.last.error, causeOf);
    if (cause == null || !seen.add(cause.error)) break;
    chain.add(cause);
  }
  return chain;
}

/// The errors inside each [ParallelWaitError] of [chain], with their own causes.
List<RelatedError> relatedErrors(List<ChainedError> chain, UpwatchCauseOf? causeOf) {
  final related = <RelatedError>[];
  final seen = Set<Object>.identity()..addAll(chain.map((c) => c.error));

  void add(ChainedError? e, String relation, int parent) {
    if (e != null && related.length < maxErrors && seen.add(e.error)) {
      related.add(RelatedError(e.error, e.stackTrace, relation, parent));
    }
  }

  for (var i = 0; i < chain.length + related.length; i++) {
    final error = i < chain.length ? chain[i].error : related[i - chain.length].error;
    if (error is ParallelWaitError) {
      for (final e in _errorsOf(error)) {
        add(_unwrap(e), 'aggregate', i);
      }
    }
    if (i >= chain.length) add(_causeOf(error, causeOf), 'cause', i);
  }
  return related;
}

ChainedError? _causeOf(Object error, UpwatchCauseOf? causeOf) {
  if (error is AsyncError) return _unwrap(error);
  try {
    final cause = causeOf?.call(error);
    return cause == null ? null : _unwrap(cause);
  } catch (_) {
    return null; // the app's callback failed
  }
}

ChainedError _unwrap(Object error) => switch (error) {
      AsyncError() => ChainedError(error.error, error.stackTrace),
      Error() => ChainedError(error, error.stackTrace),
      _ => ChainedError(error, null),
    };

/// `[f, g].wait` has a list of errors, `(f, g).wait` a record; `null` for what succeeded. The fields
/// of a record can only be read by its shape: dart:async has `wait` for 2 to 9 futures.
Iterable<Object> _errorsOf(ParallelWaitError<Object?, Object?> error) {
  final List<Object?> errors = switch (error.errors) {
    Iterable<Object?> list => list.toList(),
    (Object? a, Object? b) => [a, b],
    (Object? a, Object? b, Object? c) => [a, b, c],
    (Object? a, Object? b, Object? c, Object? d) => [a, b, c, d],
    (Object? a, Object? b, Object? c, Object? d, Object? e) => [a, b, c, d, e],
    (Object? a, Object? b, Object? c, Object? d, Object? e, Object? f) => [a, b, c, d, e, f],
    (Object? a, Object? b, Object? c, Object? d, Object? e, Object? f, Object? g) => [a, b, c, d, e, f, g],
    (Object? a, Object? b, Object? c, Object? d, Object? e, Object? f, Object? g, Object? h) =>
      [a, b, c, d, e, f, g, h],
    (Object? a, Object? b, Object? c, Object? d, Object? e, Object? f, Object? g, Object? h, Object? i) =>
      [a, b, c, d, e, f, g, h, i],
    _ => const [],
  };
  return errors.whereType<Object>();
}
