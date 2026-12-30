import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trail_path/core/domain/battery_policy.dart';
import 'package:trail_path/core/domain/geo_math.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/infrastructure/recording/geolocator_track_recorder.dart';

// These recorder fixtures have no widgets. Run in the real Dart event loop:
// fake widget-clock teardown can leave native-style stream cleanup unresolved.
void recorderTest(String description, Future<void> Function() body) {
  test(description, body, timeout: const Timeout(Duration(seconds: 20)));
}

Future<void> settleEvents() => Future<void>.delayed(Duration.zero);

Future<void> closeFeed(StreamController<Position> feed) async {
  if (!feed.isClosed) {
    await feed.close().timeout(const Duration(seconds: 2));
  }
}

Position samplePosition(
  double latitude,
  double elevationMeters,
  DateTime timestamp, {
  double longitude = 11,
  double accuracy = 3,
  double speed = 0,
}) => Position(
  longitude: longitude,
  latitude: latitude,
  timestamp: timestamp,
  accuracy: accuracy,
  altitude: elevationMeters,
  altitudeAccuracy: 1,
  heading: 0,
  headingAccuracy: 1,
  speed: speed,
  speedAccuracy: 1,
);

void main() {
  for (final superseded in [false, true]) {
    recorderTest(
      'resume failure respects native session ownership (superseded=$superseded)',
      () async {
        final feed = StreamController<Position>.broadcast();
        final permissionEntered = Completer<void>();
        final stalledPermission = Completer<LocationPermission>();
        var permissionCalls = 0;
        var wall = DateTime.utc(2026, 12, 27);
        final recorder = GeolocatorTrackRecorder(
          isLocationServiceEnabled: () async => true,
          checkPermission: () {
            if (++permissionCalls == 2) {
              permissionEntered.complete();
              return stalledPermission.future;
            }
            return Future.value(LocationPermission.whileInUse);
          },
          positionStream: (_) => feed.stream,
          wallNow: () => wall,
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
          await closeFeed(feed);
        });
        await recorder.start();
        feed.add(samplePosition(45, 100, wall));
        await settleEvents();
        final first = events.last.points.single;
        await recorder.pause();
        wall = wall.add(const Duration(seconds: 20));
        final resuming = recorder.resume();
        final observed = superseded
            ? resuming
            : expectLater(resuming, throwsA(isA<StateError>()));
        await permissionEntered.future;
        if (superseded) await recorder.setBatteryMode(BatteryMode.saver);
        stalledPermission.completeError(
          StateError('stalled permission failure'),
        );
        await observed;
        await settleEvents();
        expect(events.last.points, [first]);
        expect(errors, isEmpty);
        if (!superseded) {
          expect(events.last.status, TrackRecorderStatus.paused);
          await recorder.resume();
        }
        await settleEvents();
        expect(events.last.status, TrackRecorderStatus.recording);
        feed.add(
          samplePosition(45.001, 110, wall.add(const Duration(seconds: 1))),
        );
        await settleEvents();
        expect(events.last.points, hasLength(2));
        expect(events.last.points.first, first);
        expect(events.last.status, TrackRecorderStatus.recording);
        expect(errors, isEmpty);
      },
    );
  }

  recorderTest(
    'malformed native GPS fixes never enter trace or alter its anchor',
    () async {
      final feed = StreamController<Position>.broadcast();
      final recorder = GeolocatorTrackRecorder(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        positionStream: (_) => feed.stream,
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
        await closeFeed(feed);
      });

      await recorder.start();
      final first = DateTime.utc(2026, 12, 27);
      final fresh = first.add(const Duration(seconds: 20));
      feed.add(samplePosition(45, 100, first, speed: 2));
      await settleEvents();
      final anchor = events.last.points.single;
      final invalid = [
        samplePosition(double.nan, 200, fresh),
        samplePosition(double.infinity, 200, fresh),
        samplePosition(90.01, 200, fresh),
        samplePosition(-90.01, 200, fresh),
        samplePosition(45, 200, fresh, longitude: double.nan),
        samplePosition(45, 200, fresh, longitude: double.negativeInfinity),
        samplePosition(45, 200, fresh, longitude: 180.01),
        samplePosition(45, 200, fresh, longitude: -180.01),
        samplePosition(45, 200, fresh, accuracy: double.nan),
        samplePosition(45, 200, fresh, accuracy: double.infinity),
        samplePosition(45, 200, fresh, accuracy: -1),
      ];
      for (final position in invalid) {
        feed.add(position);
        await settleEvents();
        expect(events.last.points, [anchor]);
        expect(events.last.distanceMeters, 0);
        expect(events.last.ascentMeters, 0);
        expect(events.last.accuracyMeters, isNull);
        expect(events.last.currentSpeedMetersPerSecond, isNull);
        expect(events.last.status, TrackRecorderStatus.recording);
        expect(errors, isEmpty);
      }

      // Rejection does not advance the ordering boundary. A valid fix at
      // exactly the same timestamp can still extend the original segment.
      feed.add(samplePosition(45.0001, 105, fresh, accuracy: 0, speed: 3));
      await settleEvents();
      final valid = events.last;
      expect(valid.points, hasLength(2));
      expect(
        valid.distanceMeters,
        closeTo(haversineMeters(anchor, valid.points.last), 0.001),
      );
      expect(valid.ascentMeters, 5);
      expect(valid.accuracyMeters, 0);
      expect(valid.currentSpeedMetersPerSecond, 3);

      // A stale malformed fix must not overwrite newer valid telemetry.
      feed.add(samplePosition(double.nan, 200, first));
      await settleEvents();
      expect(events.last.accuracyMeters, 0);
      expect(events.last.currentSpeedMetersPerSecond, 3);

      // Valid low-quality telemetry remains visible, but is not recorded.
      feed.add(
        samplePosition(
          45.0002,
          200,
          fresh.add(const Duration(seconds: 20)),
          accuracy: 10000,
          speed: 4,
        ),
      );
      await settleEvents();
      expect(events.last.points, valid.points);
      expect(events.last.accuracyMeters, 10000);
      expect(events.last.currentSpeedMetersPerSecond, 4);
      final completed = await recorder.stop();
      expect(completed.points, valid.points);
      expect(completed.distanceMeters, valid.distanceMeters);
      expect(completed.ascentMeters, valid.ascentMeters);
      expect(errors, isEmpty);
    },
  );

  recorderTest(
    'GPS failure pauses the same trace until explicit resume',
    () async {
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
          await closeFeed(feed);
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
      await settleEvents();
      expect(events.last.points, hasLength(1));
      expect(events.last.status, TrackRecorderStatus.recording);

      final failure = StateError('GPS unavailable');
      feeds.single.addError(failure);
      await settleEvents();
      expect(events.last.status, TrackRecorderStatus.paused);
      expect(events.last.points, hasLength(1));
      expect(events.last.currentSpeedMetersPerSecond, isNull);
      expect(events.last.accuracyMeters, isNull);
      expect(errors, [failure]);

      final count = events.length;
      final elapsed = events.last.elapsed;
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(
        events.length,
        count,
        reason: 'Failed GPS must not emit timer ticks.',
      );
      expect(events.last.elapsed, elapsed);

      final resuming = recorder.resume();
      await settleEvents();
      expect(
        feeds,
        hasLength(1),
        reason: 'Do not overlap the interrupted stream.',
      );
      expect(events.last.status, TrackRecorderStatus.paused);
      firstCleanup.complete();
      await resuming;
      await settleEvents();
      expect(feeds, hasLength(2));
      expect(events.last.status, TrackRecorderStatus.recording);
      expect(events.last.points, hasLength(1));

      // Closing an old feed must not invalidate the resumed generation.
      await closeFeed(feeds.first);
      await settleEvents();
      expect(events.last.status, TrackRecorderStatus.recording);
      expect(errors, hasLength(1));

      // Unexpected native stream completion also pauses, with a visible error.
      await closeFeed(feeds.last);
      await settleEvents();
      expect(events.last.status, TrackRecorderStatus.paused);
      expect(events.last.points, hasLength(1));
      expect(errors, hasLength(2));
      expect(errors.last.toString(), contains('Location updates stopped.'));

      final finished = await recorder.stop();
      expect(finished.points, hasLength(1));
      expect(finished.status, TrackRecorderStatus.completed);
    },
  );

  for (final interrupt in [false, true]) {
    recorderTest(
      '${interrupt ? 'GPS interruption' : 'Explicit pause'} does not bridge the unrecorded gap',
      () async {
        final feeds = <StreamController<Position>>[];
        final recorder = GeolocatorTrackRecorder(
          isLocationServiceEnabled: () async => true,
          checkPermission: () async => LocationPermission.whileInUse,
          positionStream: (_) {
            final feed = StreamController<Position>.broadcast();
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
          await subscription.cancel();
          await recorder.dispose();
          for (final feed in feeds) {
            await closeFeed(feed);
          }
        });

        await recorder.start();
        final earlier = DateTime.now().subtract(const Duration(minutes: 5));
        feeds.single.add(samplePosition(45, 100, earlier));
        feeds.single.add(
          samplePosition(
            45.0001,
            104,
            earlier.add(const Duration(seconds: 20)),
          ),
        );
        await settleEvents();
        final before = events.last;
        expect(before.points, hasLength(2));
        expect(before.distanceMeters, greaterThan(0));
        expect(before.ascentMeters, 4);

        if (interrupt) {
          feeds.single.addError(StateError('GPS unavailable'));
        } else {
          await recorder.pause();
        }
        await settleEvents();
        expect(events.last.status, TrackRecorderStatus.paused);
        expect(events.last.distanceMeters, before.distanceMeters);
        expect(events.last.ascentMeters, before.ascentMeters);
        expect(errors, hasLength(interrupt ? 1 : 0));

        await recorder.resume();
        await settleEvents();
        expect(feeds, hasLength(2));
        expect(events.last.status, TrackRecorderStatus.recording);
        // A provider can return an old cached fix through its *new* stream.
        feeds.last.add(samplePosition(45.01, 300, earlier));
        await settleEvents();
        expect(events.last.points, before.points);
        expect(events.last.distanceMeters, before.distanceMeters);
        expect(events.last.ascentMeters, before.ascentMeters);

        final fresh = DateTime.now().add(const Duration(seconds: 1));
        feeds.last.add(samplePosition(45.02, 500, fresh));
        await settleEvents();
        final firstFresh = events.last;
        expect(firstFresh.points, hasLength(3));
        expect(firstFresh.distanceMeters, before.distanceMeters);
        expect(firstFresh.ascentMeters, before.ascentMeters);

        // A continuous battery rebind keeps the active anchor, but must reject
        // cached fixes that are older than it (even within the resumed interval).
        await recorder.setBatteryMode(BatteryMode.performance);
        expect(feeds, hasLength(3));
        feeds.last.add(
          samplePosition(
            45.03,
            600,
            fresh.subtract(const Duration(milliseconds: 500)),
            accuracy: 20,
            speed: 9,
          ),
        );
        feeds.last.add(
          samplePosition(45.031, 650, fresh, accuracy: 25, speed: 10),
        );
        await settleEvents();
        expect(events.last.points, firstFresh.points);
        expect(events.last.distanceMeters, firstFresh.distanceMeters);
        expect(events.last.ascentMeters, firstFresh.ascentMeters);
        expect(
          events.last.currentSpeedMetersPerSecond,
          firstFresh.currentSpeedMetersPerSecond,
        );
        expect(events.last.accuracyMeters, firstFresh.accuracyMeters);

        feeds.last.add(
          samplePosition(45.0201, 505, fresh.add(const Duration(seconds: 20))),
        );
        await settleEvents();
        final finished = await recorder.stop();
        expect(finished.points, hasLength(4));
        expect(finished.points.take(2), before.points);
        expect(
          finished.distanceMeters,
          closeTo(
            before.distanceMeters +
                haversineMeters(finished.points[2], finished.points[3]),
            0.001,
          ),
        );
        expect(finished.ascentMeters, before.ascentMeters + 5);
      },
    );
  }

  recorderTest(
    'restored paused draft retains totals and starts a fresh segment',
    () async {
      final feed = StreamController<Position>.broadcast();
      final recorder = GeolocatorTrackRecorder(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        positionStream: (_) => feed.stream,
      );
      final events = <TrackRecorderSnapshot>[];
      final subscription = recorder.snapshots.listen(events.add);
      addTearDown(() async {
        await subscription.cancel();
        await recorder.dispose();
        await closeFeed(feed);
      });
      const restored = TrackRecorderSnapshot(
        status: TrackRecorderStatus.paused,
        points: [
          GeoPoint(latitude: 45, longitude: 11, elevationMeters: 100),
          GeoPoint(latitude: 45.0001, longitude: 11, elevationMeters: 120),
        ],
        distanceMeters: 140,
        ascentMeters: 20,
        elapsed: Duration(minutes: 4),
      );
      await recorder.restore(restored);
      await recorder.resume();
      final fresh = DateTime.now().add(const Duration(seconds: 1));
      feed.add(samplePosition(45.02, 500, fresh));
      await settleEvents();
      expect(events.last.points, hasLength(3));
      expect(events.last.distanceMeters, 140);
      expect(events.last.ascentMeters, 20);
      feed.add(
        samplePosition(45.0201, 505, fresh.add(const Duration(seconds: 20))),
      );
      await settleEvents();
      final finished = await recorder.stop();
      expect(finished.points.take(2), restored.points);
      expect(
        finished.distanceMeters,
        closeTo(
          140 + haversineMeters(finished.points[2], finished.points[3]),
          0.001,
        ),
      );
      expect(finished.ascentMeters, 25);
    },
  );

  recorderTest('continuous battery rebinding retains segment anchor', () async {
    final feeds = <StreamController<Position>>[];
    final recorder = GeolocatorTrackRecorder(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.whileInUse,
      positionStream: (_) {
        final feed = StreamController<Position>.broadcast();
        feeds.add(feed);
        return feed.stream;
      },
    );
    final events = <TrackRecorderSnapshot>[];
    final subscription = recorder.snapshots.listen(events.add);
    addTearDown(() async {
      await subscription.cancel();
      await recorder.dispose();
      for (final feed in feeds) {
        await closeFeed(feed);
      }
    });

    await recorder.start();
    final earlier = DateTime.now();
    feeds.single.add(samplePosition(45, 100, earlier));
    await settleEvents();
    expect(events.last.points, hasLength(1));
    await recorder.setBatteryMode(BatteryMode.performance);
    expect(feeds, hasLength(2));
    feeds.last.add(
      samplePosition(45.0001, 104, earlier.add(const Duration(seconds: 20))),
    );
    await settleEvents();
    final finished = await recorder.stop();
    expect(finished.points, hasLength(2));
    expect(
      finished.distanceMeters,
      closeTo(haversineMeters(finished.points[0], finished.points[1]), 0.001),
    );
    expect(finished.ascentMeters, 4);
  });

  recorderTest(
    'elapsed recording time ignores wall clock jumps and paused time',
    () async {
      final feeds = <StreamController<Position>>[];
      var monotonic = const Duration(seconds: 100);
      var wall = DateTime.utc(2026, 12, 27, 12);
      final recorder = GeolocatorTrackRecorder(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        monotonicNow: () => monotonic,
        wallNow: () => wall,
        positionStream: (_) {
          final feed = StreamController<Position>.broadcast();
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
        await subscription.cancel();
        await recorder.dispose();
        for (final feed in feeds) {
          await closeFeed(feed);
        }
      });

      await recorder.start();
      monotonic += const Duration(seconds: 10);
      wall = wall.subtract(const Duration(days: 1));
      feeds.single.add(samplePosition(45, 100, wall));
      await settleEvents();
      expect(events.last.elapsed, const Duration(seconds: 10));
      await recorder.pause();
      await settleEvents();
      expect(events.last.status, TrackRecorderStatus.paused);
      expect(events.last.elapsed, const Duration(seconds: 10));

      monotonic += const Duration(hours: 2);
      wall = wall.add(const Duration(days: 3));
      await recorder.resume();
      await settleEvents();
      expect(events.last.elapsed, const Duration(seconds: 10));
      final resumedWall = wall;
      monotonic += const Duration(seconds: 14);
      wall = wall.add(const Duration(days: 1));
      // Fresh GPS timestamp remains wall-based, but duration does not.
      feeds.last.add(
        samplePosition(45.01, 200, resumedWall.add(const Duration(seconds: 1))),
      );
      await settleEvents();
      expect(events.last.points, hasLength(2));
      expect(events.last.elapsed, const Duration(seconds: 24));

      feeds.last.addError(StateError('GPS unavailable'));
      await settleEvents();
      expect(events.last.status, TrackRecorderStatus.paused);
      expect(events.last.elapsed, const Duration(seconds: 24));
      expect(errors, hasLength(1));
      monotonic += const Duration(hours: 1);
      wall = wall.subtract(const Duration(days: 2));
      final completed = await recorder.stop();
      expect(completed.elapsed, const Duration(seconds: 24));
    },
  );

  recorderTest(
    'restored elapsed total uses the new process clock only after resume',
    () async {
      final feed = StreamController<Position>.broadcast();
      var monotonic = const Duration(hours: 5);
      var wall = DateTime.utc(2026, 12, 28);
      final recorder = GeolocatorTrackRecorder(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        monotonicNow: () => monotonic,
        wallNow: () => wall,
        positionStream: (_) => feed.stream,
      );
      final events = <TrackRecorderSnapshot>[];
      final subscription = recorder.snapshots.listen(events.add);
      addTearDown(() async {
        await subscription.cancel();
        await recorder.dispose();
        await closeFeed(feed);
      });

      const restored = TrackRecorderSnapshot(
        status: TrackRecorderStatus.paused,
        points: [
          GeoPoint(latitude: 45, longitude: 11, elevationMeters: 100),
          GeoPoint(latitude: 45.0001, longitude: 11, elevationMeters: 120),
        ],
        distanceMeters: 140,
        ascentMeters: 20,
        elapsed: Duration(minutes: 4),
      );
      await recorder.restore(restored);
      await settleEvents();
      expect(events.last.elapsed, restored.elapsed);
      monotonic += const Duration(minutes: 20);
      wall = wall.add(const Duration(hours: 8));
      await recorder.resume();
      await settleEvents();
      expect(events.last.elapsed, restored.elapsed);
      monotonic += const Duration(seconds: 7);
      wall = wall.subtract(const Duration(days: 9));
      final finished = await recorder.stop();
      expect(finished.elapsed, restored.elapsed + const Duration(seconds: 7));
      expect(finished.points, restored.points);
      expect(finished.distanceMeters, restored.distanceMeters);
      expect(finished.ascentMeters, restored.ascentMeters);
    },
  );

  recorderTest(
    'battery mode stream restart failure pauses without escaping',
    () async {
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
        await closeFeed(feed);
      });
      await recorder.start();
      await settleEvents();
      await recorder.setBatteryMode(BatteryMode.saver);
      await settleEvents();
      expect(starts, 2);
      expect(events.last.status, TrackRecorderStatus.paused);
      expect(errors.single.toString(), contains('native restart failed'));
      final count = events.length;
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(events.length, count);
    },
  );

  recorderTest(
    'successive battery rebinds wait for the same native cleanup',
    () async {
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
        if (opened.isNotEmpty) await closeFeed(first);
        await closeFeed(second);
      });
      await recorder.start();
      final slow = recorder.setBatteryMode(BatteryMode.saver);
      await settleEvents();
      final latest = recorder.setBatteryMode(BatteryMode.performance);
      await settleEvents();
      expect(opened, hasLength(1));

      release.complete();
      await Future.wait([slow, latest]);
      await settleEvents();
      expect(opened, hasLength(2));
      expect(opened.last.accuracy, LocationAccuracy.bestForNavigation);
      expect(events.last.status, TrackRecorderStatus.recording);
      await recorder.stop();
    },
  );

  for (final stop in [false, true]) {
    recorderTest(
      'Explicit ${stop ? 'stop' : 'pause'} waits for pending rebind',
      () async {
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
          if (starts > 0) await closeFeed(first);
          await closeFeed(resumed);
        });
        await recorder.start();
        await settleEvents();
        final rebind = recorder.setBatteryMode(BatteryMode.saver);
        await settleEvents();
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
        await settleEvents();
        expect(completed, isFalse);
        expect(starts, 1);

        release.complete();
        await rebind;
        await transition;
        await settleEvents();
        expect(completed, isTrue);
        expect(starts, 1);
        expect(errors, isEmpty);
        if (stop) {
          expect(finished!.status, TrackRecorderStatus.completed);
        } else {
          expect(events.last.status, TrackRecorderStatus.paused);
          await recorder.resume();
          await settleEvents();
          expect(starts, 2);
          expect(events.last.status, TrackRecorderStatus.recording);
          await recorder.stop();
        }
      },
    );
  }

  recorderTest(
    'cleanup failure is visible and denies all new watchers',
    () async {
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
        if (starts > 0) await closeFeed(feed);
      });
      await recorder.start();
      await settleEvents();
      await recorder.setBatteryMode(BatteryMode.saver);
      await settleEvents();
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
      await expectLater(
        recorder.start(),
        throwsA(isA<TrackRecorderException>()),
      );
      expect(starts, 1);
    },
  );
}
