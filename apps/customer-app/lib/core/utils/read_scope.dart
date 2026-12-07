import 'dart:async';

/// A lifecycle signal that keeps the domain independent of HTTP libraries.
class ReadScope {
  final _cancelled = Completer<void>();

  Future<void> get cancelled => _cancelled.future;
  bool get isCancelled => _cancelled.isCompleted;

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
}
