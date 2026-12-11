import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinda_track_v2/utils/camera_handoff.dart';

void main() {
  test('waits for every registered release before completing', () async {
    final first = Completer<void>();
    final second = Completer<void>();
    CameraHandoff.registerRelease(first.future);
    CameraHandoff.registerRelease(second.future);

    var opened = false;
    final wait = CameraHandoff.waitForRelease().then((_) => opened = true);

    await Future<void>.delayed(Duration.zero);
    expect(opened, isFalse);

    first.complete();
    await Future<void>.delayed(Duration.zero);
    expect(opened, isFalse, reason: 'second camera is still closing');

    second.complete();
    await wait;
    expect(opened, isTrue);
  });

  test('a failed release does not block the next scanner', () async {
    CameraHandoff.registerRelease(Future<void>.error(StateError('close failed')));
    await CameraHandoff.waitForRelease(); // completes, does not throw
  });

  test('a hung release times out instead of blocking forever', () async {
    CameraHandoff.registerRelease(Completer<void>().future); // never completes
    final sw = Stopwatch()..start();
    await CameraHandoff.waitForRelease(
      timeout: const Duration(milliseconds: 50),
    );
    expect(sw.elapsedMilliseconds, lessThan(1000));
  });
}
