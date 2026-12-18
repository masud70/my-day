import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// A task that runs once at a time: calls while it runs share its future.
/// It is marked done however it ends, even when it returns straight away.
class Job {
  /// Called once a run has finished.
  final VoidCallback? onDone;

  Job({this.onDone});

  Future<void>? _running;

  bool get busy => _running != null;

  Future<void> run(Future<void> Function() body) {
    final running = _running;
    if (running != null) return running;
    final done = Completer<void>();
    _running = done.future;
    () async {
      try {
        await body();
      } catch (_) {
      } finally {
        _running = null;
        done.complete();
        onDone?.call();
      }
    }();
    return done.future;
  }
}
