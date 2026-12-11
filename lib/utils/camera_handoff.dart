import 'dart:async';

/// Serializes access to the back camera between the two scanner plugins.
///
/// The barcode scanner (`mobile_scanner`) and the AI photo scanner (`camera`)
/// open the camera independently, and Android lets only one client hold it.
/// Closing a camera is asynchronous, so a scanner that opens right after the
/// other is disposed can find the camera still busy and fail to start.
///
/// Whoever releases the camera registers the release future here; whoever
/// opens it next awaits [waitForRelease] first.
class CameraHandoff {
  CameraHandoff._();

  static Future<void> _pending = Future<void>.value();

  /// Records that the camera is being released by [release]. Errors are
  /// swallowed: a failed close must not block the next scanner forever.
  static void registerRelease(Future<void> release) {
    final previous = _pending;
    final settled = release.then<void>((_) {}, onError: (Object _) {});
    _pending = Future.wait<void>([previous, settled]).then<void>((_) {});
  }

  /// Completes once every registered release has finished, or after
  /// [timeout] so a hung plugin can't leave the scanner blank.
  static Future<void> waitForRelease({
    Duration timeout = const Duration(seconds: 3),
  }) {
    return _pending.timeout(timeout, onTimeout: () {});
  }
}
