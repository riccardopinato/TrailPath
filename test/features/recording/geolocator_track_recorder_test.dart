import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trail_path/core/domain/battery_policy.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/infrastructure/recording/geolocator_track_recorder.dart';

void main() {
  testWidgets('GPS failure pauses the same trace until explicit resume', (
    tester,
  ) async {
    final feeds = <StreamController<Position>>[];
    final firstCleanup = Completer<void>();
    final recorder = GeolocatorTrackRecorder(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.whileInUse,
      positionStream: (_) {
        final feed = feeds.isEmpty
            ? StreamController<Position>(onCancel: () => firstCleanup.future)
            : StreamController<Position>.broadcast();
        feeds.add(feed);
        return feed.stream;
      },
    );
    final events = <TrackRecorderSnapshot>[];
    final errors = <Object>[];
    final subscription = recorder.snapshots.listen(
      events.add,
      onError: (Object error) => errors.add(error),
    );
    addTearDown(() async {
      if (!firstCleanup.isCompleted) firstCleanup.complete();
      await subscription.cancel();
      await recorder.dispose();
      for (final feed in feeds) {
        if (!feed.isClosed) await feed.close();
      }
    });

    await recorder.start();
    feeds.single.add(
      Position(
        longitude: 11,
        latitude: 45,
        timestamp: DateTime.utc(2026, 12, 27),
        accuracy: 3,
        altitude: 100,
        altitudeAccuracy: 1,
        heading: 0,
        headingAccuracy: 1,
        speed: 0,
        speedAccuracy: 1,
      ),
    );
    await tester.pump();
    expect(events.last.points, hasLength(1));
    expect(events.last.status, TrackRecorderStatus.recording);

    final failure = StateError('GPS unavailable');
    feeds.single.addError(failure);
    await tester.pump();
    expect(events.last.status, TrackRecorderStatus.paused);
    expect(events.last.points, hasLength(1));
    expect(events.last.currentSpeedMetersPerSecond, isNull);
    expect(events.last.accuracyMeters, isNull);
    expect(errors, [failure]);

    final count = events.length;
    final elapsed = events.last.elapsed;
    await tester.pump(const Duration(seconds: 3));
    expect(
      events.length,
      count,
      reason: 'Failed GPS must not emit timer ticks.',
    );
    expect(events.last.elapsed, elapsed);

    final resuming = recorder.resume();
    await tester.pump();
    expect(
      feeds,
      hasLength(1),
      reason: 'Do not overlap the interrupted stream.',
    );
    expect(events.last.status, TrackRecorderStatus.paused);
    firstCleanup.complete();
    await resuming;
    await tester.pump();
    expect(feeds, hasLength(2));
    expect(events.last.status, TrackRecorderStatus.recording);
    expect(events.last.points, hasLength(1));

    // Closing an old feed must not invalidate the resumed generation.
    await feeds.first.close();
    await tester.pump();
    expect(events.last.status, TrackRecorderStatus.recording);
    expect(errors, hasLength(1));

    // Unexpected native stream completion also pauses, with a visible error.
    await feeds.last.close();
    await tester.pump();
    expect(events.last.status, TrackRecorderStatus.paused);
    expect(events.last.points, hasLength(1));
    expect(errors, hasLength(2));
    expect(errors.last.toString(), contains('Location updates stopped.'));

    final finished = await recorder.stop();
    expect(finished.points, hasLength(1));
    expect(finished.status, TrackRecorderStatus.completed);
  });

  testWidgets('battery mode stream restart failure pauses without escaping', (
    tester,
  ) async {
    final feed = StreamController<Position>.broadcast();
    var starts = 0;
    final recorder = GeolocatorTrackRecorder(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.whileInUse,
      positionStream: (_) {
        if (++starts == 1) return feed.stream;
        throw StateError('native restart failed');
      },
    );
    final events = <TrackRecorderSnapshot>[];
    final errors = <Object>[];
    final subscription = recorder.snapshots.listen(
      events.add,
      onError: (Object error) => errors.add(error),
    );
    addTearDown(() async {
      await subscription.cancel();
      await recorder.dispose();
      await feed.close();
    });
    await recorder.start();
    await tester.pump();
    await recorder.setBatteryMode(BatteryMode.saver);
    await tester.pump();
    expect(starts, 2);
    expect(events.last.status, TrackRecorderStatus.paused);
    expect(errors.single.toString(), contains('native restart failed'));
    final count = events.length;
    await tester.pump(const Duration(seconds: 3));
    expect(events.length, count);
  });

  testWidgets('successive battery rebinds wait for the same native cleanup', (
    tester,
  ) async {
    final release = Completer<void>();
    final first = StreamController<Position>(onCancel: () => release.future);
    final second = StreamController<Position>.broadcast();
    final opened = <LocationSettings>[];
    final recorder = GeolocatorTrackRecorder(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.whileInUse,
      positionStream: (settings) {
        opened.add(settings);
        return opened.length == 1 ? first.stream : second.stream;
      },
    );
    final events = <TrackRecorderSnapshot>[];
    final subscription = recorder.snapshots.listen(events.add);
    addTearDown(() async {
      if (!release.isCompleted) release.complete();
      await subscription.cancel();
      await recorder.dispose();
      await first.close();
      await second.close();
    });
    await recorder.start();
    final slow = recorder.setBatteryMode(BatteryMode.saver);
    await tester.pump();
    final latest = recorder.setBatteryMode(BatteryMode.performance);
    await tester.pump();
    expect(opened, hasLength(1));

    release.complete();
    await Future.wait([slow, latest]);
    await tester.pump();
    expect(opened, hasLength(2));
    expect(opened.last.accuracy, LocationAccuracy.bestForNavigation);
    expect(events.last.status, TrackRecorderStatus.recording);
    await recorder.stop();
  });

  for (final stop in [false, true]) {
    testWidgets(
      'Explicit ${stop ? 'stop' : 'pause'} waits for pending rebind',
      (tester) async {
        final release = Completer<void>();
        final first = StreamController<Position>(
          onCancel: () => release.future,
        );
        final resumed = StreamController<Position>.broadcast();
        var starts = 0;
        final recorder = GeolocatorTrackRecorder(
          isLocationServiceEnabled: () async => true,
          checkPermission: () async => LocationPermission.whileInUse,
          positionStream: (_) => ++starts == 1 ? first.stream : resumed.stream,
        );
        final events = <TrackRecorderSnapshot>[];
        final errors = <Object>[];
        final subscription = recorder.snapshots.listen(
          events.add,
          onError: (Object error) => errors.add(error),
        );
        addTearDown(() async {
          if (!release.isCompleted) release.complete();
          await subscription.cancel();
          await recorder.dispose();
          await first.close();
          await resumed.close();
        });
        await recorder.start();
        await tester.pump();
        final rebind = recorder.setBatteryMode(BatteryMode.saver);
        await tester.pump();
        var completed = false;
        TrackRecorderSnapshot? finished;
        final transition = stop
            ? recorder.stop().then((snapshot) {
                finished = snapshot;
                completed = true;
              })
            : recorder.pause().then((_) {
                completed = true;
              });
        await tester.pump();
        expect(completed, isFalse);
        expect(starts, 1);

        release.complete();
        await rebind;
        await transition;
        await tester.pump();
        expect(completed, isTrue);
        expect(starts, 1);
        expect(errors, isEmpty);
        if (stop) {
          expect(finished!.status, TrackRecorderStatus.completed);
        } else {
          expect(events.last.status, TrackRecorderStatus.paused);
          await recorder.resume();
          await tester.pump();
          expect(starts, 2);
          expect(events.last.status, TrackRecorderStatus.recording);
          await recorder.stop();
        }
      },
    );
  }

  testWidgets('cleanup failure is visible and denies all new watchers', (
    tester,
  ) async {
    final feed = StreamController<Position>(
      onCancel: () async => throw StateError('native cancel failed'),
    );
    var starts = 0;
    final recorder = GeolocatorTrackRecorder(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.whileInUse,
      positionStream: (_) {
        starts++;
        return feed.stream;
      },
    );
    final events = <TrackRecorderSnapshot>[];
    final errors = <Object>[];
    final subscription = recorder.snapshots.listen(
      events.add,
      onError: (Object error) => errors.add(error),
    );
    addTearDown(() async {
      await subscription.cancel();
      await recorder.dispose();
      await feed.close();
    });
    await recorder.start();
    await tester.pump();
    await recorder.setBatteryMode(BatteryMode.saver);
    await tester.pump();
    expect(starts, 1);
    expect(events.last.status, TrackRecorderStatus.paused);
    expect(errors.single.toString(), contains('cleanup failed'));
    await expectLater(
      recorder.resume(),
      throwsA(isA<TrackRecorderException>()),
    );
    expect(starts, 1);
    expect(events.last.status, TrackRecorderStatus.paused);
    final saved = await recorder.stop();
    expect(saved.status, TrackRecorderStatus.completed);
    await expectLater(recorder.start(), throwsA(isA<TrackRecorderException>()));
    expect(starts, 1);
  });
}
