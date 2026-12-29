import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/database/app_database.dart';
import 'package:trail_path/core/database/database_providers.dart';
import 'package:trail_path/core/domain/battery_policy.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/services/service_contracts.dart';
import 'package:trail_path/core/services/service_providers.dart';
import 'package:trail_path/features/outdoor/application/battery_mode_controller.dart';
import 'package:trail_path/features/recording/application/recording_controller.dart';
import 'package:trail_path/infrastructure/permissions/runtime_permission_service.dart';

void main() {
  test('recording creates autosaved draft and completes activity', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });

    final controller = container.read(recordingControllerProvider.notifier);
    await controller.start();

    recorder.emit(
      const TrackRecorderSnapshot(
        status: TrackRecorderStatus.recording,
        points: [
          GeoPoint(latitude: 45, longitude: 11, elevationMeters: 100),
          GeoPoint(latitude: 45.001, longitude: 11.001, elevationMeters: 110),
          GeoPoint(latitude: 45.002, longitude: 11.002, elevationMeters: 112),
        ],
        distanceMeters: 140,
        ascentMeters: 10,
        elapsed: Duration(minutes: 2),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final draft = await database.latestRecoverableActivity();
    expect(draft, isNotNull);
    expect(draft!.distanceMeters, 140);
    expect(draft.ascentMeters, 10);

    await controller.pause();
    final pausedDraft = await database.latestRecoverableActivity();
    expect(pausedDraft, isNotNull);
    expect(pausedDraft!.isPaused, isTrue);
    expect(pausedDraft.distanceMeters, 140);

    final saved = await controller.finish('Morning trail');
    expect(saved, isTrue);
    expect(await database.latestRecoverableActivity(), isNull);

    final completed = await database.watchCompletedActivities().first;
    expect(completed, hasLength(1));
    expect(completed.first.name, 'Morning trail');
    expect(completed.first.movingSeconds, 120);
  });

  test(
    'immediate resume persists active status without additional GPS fixes',
    () async {
      final database = AppDatabase.memory();
      final recorder = _FakeTrackRecorder();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          trackRecorderProvider.overrideWithValue(recorder),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await recorder.dispose();
        await database.close();
      });
      final controller = container.read(recordingControllerProvider.notifier);
      await controller.start();
      final trace = _recordingTrace(3, 200);
      final observed = _waitForRecordingState(
        container,
        (state) => state.snapshot.points.length == 3,
      );
      recorder.emit(trace);
      final id = (await observed).activityId;
      await controller.pause();
      final paused = (await database.latestRecoverableActivity())!;
      expect(paused.id, id);
      expect(paused.isPaused, isTrue);
      expect(database.decodeActivityPoints(paused), hasLength(3));

      // The fake emits only the resume snapshot: no new points and no ticker
      // can trigger the ordinary time/point-count autosave thresholds.
      await controller.resume();
      final rows = await database
          .select(database.activities)
          .watch()
          .firstWhere(
            (rows) => rows.any((row) => row.id == id && !row.isPaused),
          )
          .timeout(const Duration(seconds: 3));
      final resumed = rows.singleWhere((row) => row.id == id);
      expect(resumed.isPaused, isFalse);
      expect(resumed.endedAt, isNull);
      expect(database.decodeActivityPoints(resumed), hasLength(3));
      expect(await controller.finish('Resumed trail'), isTrue);
      final completed =
          (await database.watchCompletedActivities().first).single;
      expect(completed.id, id);
      expect(completed.isPaused, isFalse);
      expect(completed.endedAt, isNotNull);
    },
  );

  test(
    'autosave failure stays visible across ticks until confirmed retry',
    () async {
      final database = AppDatabase.memory();
      final recorder = _FakeTrackRecorder();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          trackRecorderProvider.overrideWithValue(recorder),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await recorder.dispose();
        await database.close();
      });
      final controller = container.read(recordingControllerProvider.notifier);
      await controller.start();
      final id = container.read(recordingControllerProvider).activityId;
      await database.customStatement(
        "CREATE TRIGGER fail_autosave BEFORE UPDATE ON activities WHEN NEW.distance_meters > 0 BEGIN SELECT RAISE(FAIL, 'fixture autosave failure'); END;",
      );
      const points = [
        GeoPoint(latitude: 45, longitude: 11),
        GeoPoint(latitude: 45.001, longitude: 11.001),
        GeoPoint(latitude: 45.002, longitude: 11.002),
      ];
      final failed = _waitForRecordingState(
        container,
        (state) => state.error?.contains('fixture autosave failure') ?? false,
      );
      recorder.emit(
        const TrackRecorderSnapshot(
          status: TrackRecorderStatus.recording,
          points: points,
          distanceMeters: 200,
          elapsed: Duration(seconds: 10),
        ),
      );
      final failedState = await failed;
      expect(failedState.activityId, id);
      expect(failedState.snapshot.points, points);
      expect((await database.latestRecoverableActivity())!.distanceMeters, 0);

      // A ticker event is not a storage acknowledgement. It arrives before the
      // normal retry cadence and must not hide the warning or remove the trace.
      final updated = _waitForRecordingState(
        container,
        (state) => state.snapshot.elapsed == const Duration(seconds: 11),
      );
      recorder.emit(
        const TrackRecorderSnapshot(
          status: TrackRecorderStatus.recording,
          points: points,
          distanceMeters: 200,
          elapsed: Duration(seconds: 11),
        ),
      );
      final ticking = await updated;
      expect(ticking.error, failedState.error);
      expect(ticking.snapshot.points, points);

      await database.customStatement('DROP TRIGGER fail_autosave');
      const recovered = TrackRecorderSnapshot(
        status: TrackRecorderStatus.recording,
        points: [
          ...points,
          GeoPoint(latitude: 45.003, longitude: 11.003),
          GeoPoint(latitude: 45.004, longitude: 11.004),
          GeoPoint(latitude: 45.005, longitude: 11.005),
        ],
        distanceMeters: 500,
        elapsed: Duration(seconds: 30),
      );
      final confirmed = _waitForRecordingState(
        container,
        (state) => state.snapshot.points.length == 6 && state.error == null,
      );
      recorder.emit(recovered);
      final persisted = await confirmed;
      expect(persisted.activityId, id);
      expect(persisted.snapshot.points, recovered.points);
      final draft = (await database.latestRecoverableActivity())!;
      expect(draft.id, id);
      expect(draft.distanceMeters, 500);
      expect(database.decodeActivityPoints(draft), hasLength(6));
    },
  );

  test('zero-row autosave cannot be reported as a durable draft', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });
    final controller = container.read(recordingControllerProvider.notifier);
    await controller.start();
    final id = container.read(recordingControllerProvider).activityId!;
    await database.discardActivityDraft(id);
    final failed = _waitForRecordingState(
      container,
      (state) =>
          state.error?.contains('Activity draft no longer exists') ?? false,
    );
    const trace = TrackRecorderSnapshot(
      status: TrackRecorderStatus.recording,
      points: [
        GeoPoint(latitude: 45, longitude: 11),
        GeoPoint(latitude: 45.001, longitude: 11.001),
        GeoPoint(latitude: 45.002, longitude: 11.002),
      ],
      distanceMeters: 200,
      elapsed: Duration(seconds: 10),
    );
    recorder.emit(trace);
    await failed;
    final observed = _waitForRecordingState(
      container,
      (state) => state.snapshot.points.length == 3,
    );
    final state = await observed;
    expect(state.error, contains('Activity draft no longer exists'));
    expect(state.snapshot.points, trace.points);
    expect(state.activityId, id);
    expect(await database.latestRecoverableActivity(), isNull);
  });

  test(
    'pause checkpoint waits for older autosave and uses freshest trace',
    () async {
      final database = AppDatabase.memory();
      final recorder = _FakeTrackRecorder();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          trackRecorderProvider.overrideWithValue(recorder),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await recorder.dispose();
        await database.close();
      });
      final controller = container.read(recordingControllerProvider.notifier);
      await controller.start();
      await database.customStatement(
        'CREATE TABLE draft_write_history (distance REAL, paused INTEGER)',
      );
      await database.customStatement(
        'CREATE TRIGGER record_draft_write AFTER UPDATE ON activities '
        'BEGIN INSERT INTO draft_write_history VALUES (NEW.distance_meters, NEW.is_paused); END;',
      );

      final entered = Completer<void>();
      final release = Completer<void>();
      final blocked = database.transaction(() async {
        // Hold the real Drift transaction open so an earlier queued autosave
        // cannot complete until the explicit pause and a newer fix arrive.
        entered.complete();
        await release.future;
      });
      await entered.future;
      Future<void>? pause;
      try {
        final old = _waitForRecordingState(
          container,
          (state) => state.snapshot.distanceMeters == 200,
        );
        recorder.emit(_recordingTrace(3, 200));
        await old;
        pause = controller.pause();
        final newest = _waitForRecordingState(
          container,
          (state) => state.snapshot.distanceMeters == 500,
        );
        recorder.emit(_recordingTrace(6, 500));
        await newest;
        expect(container.read(recordingControllerProvider).isActive, isTrue);
        expect(
          container.read(recordingControllerProvider).snapshot.status,
          TrackRecorderStatus.recording,
        );
      } finally {
        release.complete();
        await blocked;
        if (pause != null) await pause;
      }
      final paused = container.read(recordingControllerProvider);
      expect(paused.snapshot.status, TrackRecorderStatus.paused);
      expect(paused.snapshot.distanceMeters, 500);
      final writes = await database
          .customSelect(
            'SELECT distance, paused FROM draft_write_history ORDER BY rowid',
          )
          .get();
      final pausedIndex = writes.indexWhere(
        (row) => row.read<int>('paused') == 1,
      );
      expect(pausedIndex, greaterThanOrEqualTo(0));
      expect(writes[pausedIndex].read<double>('distance'), 500);
      expect(
        writes.skip(pausedIndex).map((row) => row.read<int>('paused')),
        everyElement(1),
      );
      expect((await database.latestRecoverableActivity())!.distanceMeters, 500);
    },
  );

  test('failed pause checkpoint cannot expose pause and successful retry clears warning', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });
    final controller = container.read(recordingControllerProvider.notifier);
    await controller.start();
    await database.customStatement(
      "CREATE TRIGGER fail_pause BEFORE UPDATE ON activities WHEN NEW.is_paused = 1 BEGIN SELECT RAISE(FAIL, 'fixture pause failure'); END;",
    );
    await controller.pause();
    final failed = container.read(recordingControllerProvider);
    expect(failed.snapshot.status, TrackRecorderStatus.recording);
    expect(failed.error, contains('fixture pause failure'));
    expect((await database.latestRecoverableActivity())!.isPaused, isFalse);
    await database.customStatement('DROP TRIGGER fail_pause');
    await controller.pause();
    final saved = container.read(recordingControllerProvider);
    expect(saved.snapshot.status, TrackRecorderStatus.paused);
    expect(saved.error, isNull);
    expect((await database.latestRecoverableActivity())!.isPaused, isTrue);
  });

  test('verified stopped draft clears autosave warning even when finalization fails', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });
    final controller = container.read(recordingControllerProvider.notifier);
    await controller.start();
    await database.customStatement(
      "CREATE TRIGGER fail_autosave BEFORE UPDATE ON activities WHEN NEW.distance_meters > 0 BEGIN SELECT RAISE(FAIL, 'fixture autosave failure'); END;",
    );
    final failed = _waitForRecordingState(
      container,
      (state) => state.error?.contains('fixture autosave failure') ?? false,
    );
    final trace = _recordingTrace(3, 200);
    recorder.emit(trace);
    await failed;
    await database.customStatement('DROP TRIGGER fail_autosave');
    await database.customStatement(
      "CREATE TRIGGER fail_final BEFORE UPDATE OF ended_at ON activities WHEN NEW.ended_at IS NOT NULL BEGIN SELECT RAISE(FAIL, 'fixture final failure'); END;",
    );
    expect(await controller.finish('Retained'), isFalse);
    final stopped = container.read(recordingControllerProvider);
    expect(stopped.hasPendingSave, isTrue);
    expect(stopped.error, contains('fixture final failure'));
    expect(stopped.error, isNot(contains('fixture autosave failure')));
    expect(stopped.draftPersistenceError, isNull);
    expect(stopped.snapshot.points, trace.points);
    final saved = (await database.latestRecoverableActivity())!;
    expect(saved.distanceMeters, 200);
    expect(database.decodeActivityPoints(saved), hasLength(3));
    await database.customStatement('DROP TRIGGER fail_final');
    expect(await controller.finish('Retained'), isTrue);
    expect(recorder.stopCalls, 1);
  });

  test('failed start abandons its write fault before a new draft', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder()
      ..startEntered = Completer<void>()
      ..startRelease = Completer<void>()
      ..failStart = true;
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });
    await database.customStatement(
      "CREATE TRIGGER fail_start_write BEFORE UPDATE ON activities BEGIN SELECT RAISE(FAIL, 'fixture startup autosave'); END;",
    );
    final controller = container.read(recordingControllerProvider.notifier);
    final failed = _waitForRecordingState(
      container,
      (state) => state.error?.contains('fixture startup autosave') ?? false,
    );
    final starting = controller.start();
    await recorder.startEntered!.future;
    String? oldId;
    try {
      oldId = (await failed).activityId;
    } finally {
      recorder.startRelease!.complete();
      await starting;
    }
    final abandoned = container.read(recordingControllerProvider);
    expect(abandoned.activityId, isNull);
    expect(abandoned.snapshot.status, TrackRecorderStatus.idle);
    expect(abandoned.draftPersistenceError, isNull);
    expect(abandoned.error, contains('fixture recorder start failure'));
    expect(await database.latestRecoverableActivity(), isNull);

    await database.customStatement('DROP TRIGGER fail_start_write');
    recorder
      ..startEntered = null
      ..startRelease = null
      ..failStart = false;
    await controller.start();
    final fresh = container.read(recordingControllerProvider);
    expect(fresh.activityId, isNot(oldId));
    expect(fresh.draftPersistenceError, isNull);
    expect(fresh.error, isNull);
    expect(await database.select(database.activities).get(), hasLength(1));
  });

  test('failed final write keeps one stopped activity and exact trace for retry', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });
    final controller = container.read(recordingControllerProvider.notifier);
    await controller.start();
    final id = container.read(recordingControllerProvider).activityId;
    const trace = TrackRecorderSnapshot(
      status: TrackRecorderStatus.recording,
      points: [
        GeoPoint(latitude: 45, longitude: 11),
        GeoPoint(latitude: 45.001, longitude: 11.001),
      ],
      distanceMeters: 140,
      elapsed: Duration(minutes: 2),
    );
    recorder.emit(trace);
    await Future<void>.delayed(Duration.zero);
    await database.customStatement(
      "CREATE TRIGGER fail_completion BEFORE UPDATE OF ended_at ON activities WHEN NEW.ended_at IS NOT NULL BEGIN SELECT RAISE(FAIL, 'fixture completion failure'); END;",
    );
    final first = controller.finish('Retain this name');
    expect(await controller.finish('duplicate'), isFalse);
    expect(await first, isFalse);
    final pending = container.read(recordingControllerProvider);
    expect(pending.activityId, id);
    expect(pending.hasPendingSave, isTrue);
    expect(pending.snapshot.points, trace.points);
    expect(pending.snapshot.distanceMeters, 140);
    expect(pending.pendingName, 'Retain this name');
    expect(pending.error, isNotNull);
    expect(pending.isFinishing, isFalse);
    final draft = await database.latestRecoverableActivity();
    expect(draft!.id, id);
    expect(database.decodeActivityPoints(draft).map((p) => p.latitude), [
      45,
      45.001,
    ]);
    // Late recorder callbacks must not overwrite the stopped snapshot or error.
    recorder.emit(
      const TrackRecorderSnapshot(
        status: TrackRecorderStatus.idle,
        points: [],
        distanceMeters: 0,
        elapsed: Duration.zero,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(recordingControllerProvider).snapshot.points,
      trace.points,
    );
    expect(container.read(recordingControllerProvider).error, pending.error);
    await controller.start();
    expect((await database.select(database.activities).get()).length, 1);
    expect(recorder.stopCalls, 1);
    await database.customStatement('DROP TRIGGER fail_completion');
    expect(await controller.finish(pending.pendingName!), isTrue);
    expect(recorder.stopCalls, 1);
    expect(await database.latestRecoverableActivity(), isNull);
    final finished = (await database.watchCompletedActivities().first).single;
    expect(finished.id, id);
    expect(finished.name, 'Retain this name');
    expect(database.decodeActivityPoints(finished).map((p) => p.latitude), [
      45,
      45.001,
    ]);
    expect(container.read(recordingControllerProvider).hasPendingSave, isFalse);
  });

  test(
    'GPS interruption preserves paused draft and error until explicit resume',
    () async {
      final database = AppDatabase.memory();
      final recorder = _FakeTrackRecorder();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          trackRecorderProvider.overrideWithValue(recorder),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await recorder.dispose();
        await database.close();
      });
      final controller = container.read(recordingControllerProvider.notifier);
      await controller.start();
      final id = container.read(recordingControllerProvider).activityId;
      const trace = TrackRecorderSnapshot(
        status: TrackRecorderStatus.paused,
        points: [
          GeoPoint(latitude: 45, longitude: 11),
          GeoPoint(latitude: 45.001, longitude: 11.001),
        ],
        distanceMeters: 140,
        elapsed: Duration(minutes: 2),
      );
      recorder.emit(trace);
      recorder.emitError(StateError('GPS unavailable'));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final paused = container.read(recordingControllerProvider);
      expect(paused.activityId, id);
      expect(paused.snapshot.status, TrackRecorderStatus.paused);
      expect(paused.error, contains('GPS unavailable'));
      final draft = await database.latestRecoverableActivity();
      expect(draft!.id, id);
      expect(draft.isPaused, isTrue);
      expect(draft.distanceMeters, 140);
      expect(database.decodeActivityPoints(draft), hasLength(2));

      await controller.resume();
      await Future<void>.delayed(Duration.zero);
      final resumed = container.read(recordingControllerProvider);
      expect(resumed.activityId, id);
      expect(resumed.snapshot.status, TrackRecorderStatus.recording);
      expect(resumed.snapshot.points, trace.points);
      expect(resumed.error, isNull);
      expect(await controller.finish('Recovered route'), isTrue);
      expect((await database.watchCompletedActivities().first).single.id, id);
    },
  );

  test('missing or completed activity cannot be completed again', () async {
    final database = AppDatabase.memory();
    addTearDown(database.close);
    const trace = TrackRecorderSnapshot(
      status: TrackRecorderStatus.completed,
      points: [
        GeoPoint(latitude: 45, longitude: 11),
        GeoPoint(latitude: 45.001, longitude: 11.001),
      ],
      distanceMeters: 140,
      elapsed: Duration(minutes: 2),
    );
    await expectLater(
      database.completeActivity(
        activityId: 'missing',
        name: 'trace',
        snapshot: trace,
      ),
      throwsStateError,
    );
    final id = await database.createActivityDraft(profile: RouteProfile.hiking);
    await database.completeActivity(
      activityId: id,
      name: 'Original',
      snapshot: trace,
    );
    await expectLater(
      database.completeActivity(
        activityId: id,
        name: 'duplicate',
        snapshot: trace,
      ),
      throwsStateError,
    );
    await database.updateActivityDraft(
      activityId: id,
      snapshot: const TrackRecorderSnapshot(
        status: TrackRecorderStatus.paused,
        points: [],
        distanceMeters: 0,
        elapsed: Duration.zero,
      ),
    );
    final saved = (await database.watchCompletedActivities().first).single;
    expect(saved.name, 'Original');
    expect(saved.distanceMeters, 140);
    expect(database.decodeActivityPoints(saved), hasLength(2));
  });

  test('discard claims transition before delayed recorder stop', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });
    const trace = TrackRecorderSnapshot(
      status: TrackRecorderStatus.completed,
      points: [
        GeoPoint(latitude: 45, longitude: 11),
        GeoPoint(latitude: 45.001, longitude: 11.001),
      ],
      distanceMeters: 140,
      elapsed: Duration(minutes: 2),
    );
    final prior = await database.createActivityDraft(
      profile: RouteProfile.hiking,
    );
    await database.completeActivity(
      activityId: prior,
      name: 'Prior completed',
      snapshot: trace,
    );
    final controller = container.read(recordingControllerProvider.notifier);
    await controller.start();
    await controller.pause();
    final draft = container.read(recordingControllerProvider).activityId;
    expect(draft, isNotNull);
    recorder.stopEntered = Completer<void>();
    recorder.stopRelease = Completer<void>();
    final discarded = controller.discard();
    await recorder.stopEntered!.future;
    try {
      expect(await controller.finish('Must not finish'), isFalse);
      await controller.start();
      await controller.resume();
      expect(container.read(recordingControllerProvider).activityId, draft);
      expect(recorder.stopCalls, 1);
    } finally {
      recorder.stopRelease!.complete();
    }
    await discarded;
    expect(await database.latestRecoverableActivity(), isNull);
    final saved = (await database.watchCompletedActivities().first).single;
    expect(saved.id, prior);
    // Draft-only deletion never touches completed activities.
    await database.discardActivityDraft(prior);
    expect((await database.watchCompletedActivities().first).single.id, prior);
  });

  test('overlapping start creates only one recoverable activity', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final permissions = _DeferredPermissions();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
        runtimePermissionProvider.overrideWithValue(permissions),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });

    final controller = container.read(recordingControllerProvider.notifier);
    final first = controller.start();
    await permissions.entered.future;
    try {
      await controller.start();
    } finally {
      permissions.release.complete();
    }
    await first;

    final drafts = await database.select(database.activities).get();
    expect(permissions.calls, 1);
    expect(drafts, hasLength(1));
    expect(
      drafts.single.id,
      container.read(recordingControllerProvider).activityId,
    );
    await controller.discard();
    expect(await database.latestRecoverableActivity(), isNull);
  });

  test('a failed start releases the single-flight guard', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final permissions = _DeferredPermissions();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
        runtimePermissionProvider.overrideWithValue(permissions),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });

    final controller = container.read(recordingControllerProvider.notifier);
    final first = controller.start();
    await permissions.entered.future;
    permissions.release.completeError(StateError('permission failure'));
    await first;
    expect(await database.latestRecoverableActivity(), isNull);
    expect(container.read(recordingControllerProvider).error, isNotNull);

    await controller.start();
    expect(permissions.calls, 2);
    expect(await database.latestRecoverableActivity(), isNotNull);
  });

  test('failed recovery cannot hide original draft behind a new activity', () async {
    final database = AppDatabase.memory();
    final id = await database.createActivityDraft(profile: RouteProfile.hiking);
    final trace = _recordingTrace(3, 200);
    await database.updateActivityDraft(activityId: id, snapshot: trace);
    final recorder = _FakeTrackRecorder()..failRestore = true;
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });
    final controller = container.read(recordingControllerProvider.notifier);
    await controller.checkRecovery();
    expect(
      container.read(recordingControllerProvider).error,
      contains('fixture recovery failure'),
    );
    // A direct discard without a loaded draft must not clear recovery failure.
    await controller.discard();
    expect(
      container.read(recordingControllerProvider).error,
      contains('fixture recovery failure'),
    );
    expect((await database.select(database.activities).get()).single.id, id);
    expect(recorder.stopCalls, 0);
    await controller.start();
    expect(
      container.read(recordingControllerProvider).error,
      contains('fixture recovery failure'),
    );
    expect((await database.select(database.activities).get()).single.id, id);
    expect(recorder.startCalls, 0);

    recorder.failRestore = false;
    await controller.start();
    final recovered = container.read(recordingControllerProvider);
    expect(recovered.activityId, id);
    expect(recovered.hasRecoveredDraft, isTrue);
    expect(recovered.snapshot.status, TrackRecorderStatus.paused);
    expect(
      recovered.snapshot.points.map((p) => [p.latitude, p.longitude]).toList(),
      trace.points.map((p) => [p.latitude, p.longitude]).toList(),
    );
    expect(recovered.snapshot.distanceMeters, trace.distanceMeters);
    expect(recovered.error, isNull);
    expect((await database.select(database.activities).get()).single.id, id);
    expect(recorder.startCalls, 0);
  });

  test('failed recovery read is retried before creating a draft', () async {
    final database = AppDatabase.memory();
    final id = await database.createActivityDraft(profile: RouteProfile.hiking);
    final trace = _recordingTrace(3, 200);
    await database.updateActivityDraft(activityId: id, snapshot: trace);
    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });
    final controller = container.read(recordingControllerProvider.notifier);
    await database.customStatement(
      'ALTER TABLE activities RENAME TO recovery_fixture_activities',
    );
    try {
      await controller.checkRecovery();
      expect(container.read(recordingControllerProvider).error, isNotNull);
      await controller.start();
      expect(container.read(recordingControllerProvider).error, isNotNull);
      expect(recorder.startCalls, 0);
    } finally {
      await database.customStatement(
        'ALTER TABLE recovery_fixture_activities RENAME TO activities',
      );
    }
    await controller.start();
    final recovered = container.read(recordingControllerProvider);
    expect(recovered.activityId, id);
    expect(recovered.hasRecoveredDraft, isTrue);
    expect(
      recovered.snapshot.points.map((p) => [p.latitude, p.longitude]).toList(),
      trace.points.map((p) => [p.latitude, p.longitude]).toList(),
    );
    expect(recovered.error, isNull);
    expect((await database.select(database.activities).get()).single.id, id);
    expect(recorder.startCalls, 0);
  });

  for (final discard in [false, true]) {
    test(
      'terminal ${discard ? 'discard' : 'finish'} rechecks remaining draft',
      () async {
        final database = AppDatabase.memory();
        final firstId = await database.createActivityDraft(
          profile: RouteProfile.hiking,
        );
        final secondId = await database.createActivityDraft(
          profile: RouteProfile.hiking,
        );
        final traces = {
          firstId: _recordingTrace(2, 140),
          secondId: _recordingTrace(3, 200),
        };
        for (final entry in traces.entries) {
          await database.updateActivityDraft(
            activityId: entry.key,
            snapshot: entry.value,
          );
        }
        final recorder = _FakeTrackRecorder();
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(database),
            trackRecorderProvider.overrideWithValue(recorder),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await recorder.dispose();
          await database.close();
        });
        final controller = container.read(recordingControllerProvider.notifier);
        await controller.checkRecovery();
        final recoveredId = container
            .read(recordingControllerProvider)
            .activityId;
        expect(traces.keys, contains(recoveredId));
        final remainingId = traces.keys.singleWhere((id) => id != recoveredId);
        if (discard) {
          await controller.discard();
        } else {
          expect(await controller.finish('Recovered activity'), isTrue);
        }
        await controller.start();
        final recovered = container.read(recordingControllerProvider);
        expect(recovered.activityId, remainingId);
        expect(recovered.hasRecoveredDraft, isTrue);
        expect(
          recovered.snapshot.distanceMeters,
          traces[remainingId]!.distanceMeters,
        );
        expect(recorder.startCalls, 0);
        expect(
          (await database.select(database.activities).get()).length,
          discard ? 1 : 2,
        );
      },
    );
  }

  test('recording draft is restored paused after restart', () async {
    final database = AppDatabase.memory();
    final id = await database.createActivityDraft(
      profile: RouteProfile.trailRunning,
    );
    await database.updateActivityDraft(
      activityId: id,
      snapshot: const TrackRecorderSnapshot(
        status: TrackRecorderStatus.paused,
        points: [
          GeoPoint(latitude: 45, longitude: 11),
          GeoPoint(latitude: 45.002, longitude: 11.002),
        ],
        distanceMeters: 280,
        ascentMeters: 18,
        elapsed: Duration(minutes: 3),
      ),
    );

    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });

    final controller = container.read(recordingControllerProvider.notifier);
    await controller.checkRecovery();

    final state = container.read(recordingControllerProvider);
    expect(state.hasRecoveredDraft, isTrue);
    expect(state.activityId, id);
    expect(state.profile, RouteProfile.trailRunning);
    expect(state.snapshot.status, TrackRecorderStatus.paused);
    expect(state.snapshot.points, hasLength(2));
    expect(state.snapshot.distanceMeters, 280);

    await controller.resume();
    final resumed = container.read(recordingControllerProvider);
    expect(resumed.snapshot.status, TrackRecorderStatus.recording);
    expect(resumed.hasRecoveredDraft, isFalse);
  });

  test('denied resume preserves the recovered draft and discard', () async {
    final database = AppDatabase.memory();
    final id = await database.createActivityDraft(profile: RouteProfile.hiking);
    final trace = _recordingTrace(3, 250);
    await database.updateActivityDraft(activityId: id, snapshot: trace);
    final recorder = _FakeTrackRecorder();
    final permissions = _DeferredPermissions();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
        runtimePermissionProvider.overrideWithValue(permissions),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });

    final controller = container.read(recordingControllerProvider.notifier);
    await controller.checkRecovery();
    final resume = controller.resume();
    await permissions.entered.future;
    expect(
      container.read(recordingControllerProvider).hasRecoveredDraft,
      isTrue,
    );
    permissions.release.completeError(StateError('permission failure'));
    await resume;

    final recovered = container.read(recordingControllerProvider);
    expect(recovered.hasRecoveredDraft, isTrue);
    expect(recovered.activityId, id);
    expect(recovered.snapshot.status, TrackRecorderStatus.paused);
    expect(recovered.error, contains('permission failure'));
    expect((await database.latestRecoverableActivity())!.id, id);

    await controller.discard();
    expect(await database.latestRecoverableActivity(), isNull);
  });

  test('failed native resume keeps recovery visible until retry succeeds', () async {
    final database = AppDatabase.memory();
    final id = await database.createActivityDraft(profile: RouteProfile.hiking);
    await database.updateActivityDraft(
      activityId: id,
      snapshot: _recordingTrace(3, 250),
    );
    final recorder = _FakeTrackRecorder()..failResume = true;
    final permissions = _DeferredPermissions()..release.complete();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
        runtimePermissionProvider.overrideWithValue(permissions),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });

    final controller = container.read(recordingControllerProvider.notifier);
    await controller.checkRecovery();
    await controller.resume();
    final recovered = container.read(recordingControllerProvider);
    expect(recovered.hasRecoveredDraft, isTrue);
    expect(recovered.activityId, id);
    expect(recovered.snapshot.status, TrackRecorderStatus.paused);
    expect(recovered.error, contains('fixture resume failure'));
    // Native rollback is delivered through an asynchronous broadcast.
    // The late paused snapshot must not clear the error or recovery affordance.
    await Future<void>.delayed(Duration.zero);
    final afterRollback = container.read(recordingControllerProvider);
    expect(afterRollback.snapshot.status, TrackRecorderStatus.paused);
    expect(afterRollback.hasRecoveredDraft, isTrue);
    expect(afterRollback.error, contains('fixture resume failure'));
    expect(afterRollback.activityId, id);

    recorder.failResume = false;
    await controller.resume();
    final resumed = container.read(recordingControllerProvider);
    expect(resumed.hasRecoveredDraft, isFalse);
    expect(resumed.snapshot.status, TrackRecorderStatus.recording);
    expect(resumed.activityId, id);
    expect(resumed.error, isNull);
  });

  test(
    'battery mode changes wait out failed native resume and apply latest',
    () async {
      final database = AppDatabase.memory();
      final id = await database.createActivityDraft(
        profile: RouteProfile.hiking,
      );
      await database.updateActivityDraft(
        activityId: id,
        snapshot: _recordingTrace(3, 250),
      );
      final recorder = _FakeTrackRecorder()
        ..failResume = true
        ..resumeEntered = Completer<void>()
        ..resumeRelease = Completer<void>();
      final permissions = _DeferredPermissions()..release.complete();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          trackRecorderProvider.overrideWithValue(recorder),
          runtimePermissionProvider.overrideWithValue(permissions),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await recorder.dispose();
        await database.close();
      });
      final controller = container.read(recordingControllerProvider.notifier);
      await controller.checkRecovery();
      final resuming = controller.resume();
      await recorder.resumeEntered!.future;
      await Future<void>.delayed(Duration.zero);
      final battery = container.read(batteryModeProvider.notifier);
      await battery.setMode(BatteryMode.saver);
      await battery.setMode(BatteryMode.performance);
      expect(recorder.mode, BatteryMode.balanced);
      recorder.resumeRelease!.complete();
      await resuming;
      await Future<void>.delayed(Duration.zero);
      final recovered = container.read(recordingControllerProvider);
      expect(recorder.mode, BatteryMode.performance);
      expect(recovered.activityId, id);
      expect(recovered.hasRecoveredDraft, isTrue);
      expect(recovered.snapshot.status, TrackRecorderStatus.paused);
      expect(recovered.error, contains('fixture resume failure'));
      recorder.failResume = false;
      recorder.resumeEntered = recorder.resumeRelease = null;
      await controller.resume();
      await Future<void>.delayed(Duration.zero);
      final resumed = container.read(recordingControllerProvider);
      expect(resumed.snapshot.status, TrackRecorderStatus.recording);
      expect(resumed.hasRecoveredDraft, isFalse);
      expect(resumed.activityId, id);
      expect(resumed.error, isNull);
    },
  );

  test(
    'stalled deferred battery rebind does not fence pause or finish',
    () async {
      final database = AppDatabase.memory();
      final id = await database.createActivityDraft(
        profile: RouteProfile.hiking,
      );
      await database.updateActivityDraft(
        activityId: id,
        snapshot: _recordingTrace(3, 250),
      );
      final recorder = _FakeTrackRecorder()
        ..resumeEntered = Completer<void>()
        ..resumeRelease = Completer<void>()
        ..blockBatteryMode = BatteryMode.performance
        ..batteryEntered = Completer<void>()
        ..batteryRelease = Completer<void>();
      final permissions = _DeferredPermissions()..release.complete();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          trackRecorderProvider.overrideWithValue(recorder),
          runtimePermissionProvider.overrideWithValue(permissions),
        ],
      );
      addTearDown(() async {
        if (!recorder.batteryRelease!.isCompleted) {
          recorder.batteryRelease!.complete();
        }
        container.dispose();
        await recorder.dispose();
        await database.close();
      });
      final controller = container.read(recordingControllerProvider.notifier);
      await controller.checkRecovery();
      final resuming = controller.resume();
      await recorder.resumeEntered!.future;
      await Future<void>.delayed(Duration.zero);
      await container
          .read(batteryModeProvider.notifier)
          .setMode(BatteryMode.performance);
      expect(recorder.mode, BatteryMode.balanced);
      recorder.resumeRelease!.complete();
      await resuming.timeout(const Duration(seconds: 5));
      await recorder.batteryEntered!.future.timeout(const Duration(seconds: 5));
      expect(recorder.batteryRelease!.isCompleted, isFalse);

      await controller.pause().timeout(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(recordingControllerProvider).snapshot.status,
        TrackRecorderStatus.paused,
      );
      expect(recorder.batteryRelease!.isCompleted, isFalse);
      expect(
        await controller
            .finish('Recovered route')
            .timeout(const Duration(seconds: 5)),
        isTrue,
      );
      expect(recorder.batteryRelease!.isCompleted, isFalse);
      recorder.batteryRelease!.completeError(
        StateError('obsolete battery rebind'),
      );
      await Future<void>.delayed(Duration.zero);
      final finished = container.read(recordingControllerProvider);
      expect(finished.activityId, isNull);
      expect(finished.error, isNull);
    },
  );

  test('discard removes recoverable draft', () async {
    final database = AppDatabase.memory();
    final recorder = _FakeTrackRecorder();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        trackRecorderProvider.overrideWithValue(recorder),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await recorder.dispose();
      await database.close();
    });

    final controller = container.read(recordingControllerProvider.notifier);
    await controller.start();
    expect(await database.latestRecoverableActivity(), isNotNull);

    await controller.discard();
    expect(await database.latestRecoverableActivity(), isNull);
    expect(
      container.read(recordingControllerProvider).snapshot.status,
      TrackRecorderStatus.idle,
    );
  });
}

TrackRecorderSnapshot _recordingTrace(int count, double distance) {
  return TrackRecorderSnapshot(
    status: TrackRecorderStatus.recording,
    points: List.generate(
      count,
      (i) => GeoPoint(latitude: 45.0 + i * 0.001, longitude: 11.0 + i * 0.001),
    ),
    distanceMeters: distance,
    elapsed: Duration(seconds: count * 10),
  );
}

Future<RecordingState> _waitForRecordingState(
  ProviderContainer container,
  bool Function(RecordingState) predicate,
) async {
  final current = container.read(recordingControllerProvider);
  if (predicate(current)) return current;
  final result = Completer<RecordingState>();
  final subscription = container.listen(recordingControllerProvider, (_, next) {
    if (!result.isCompleted && predicate(next)) result.complete(next);
  });
  try {
    return await result.future.timeout(const Duration(seconds: 3));
  } finally {
    subscription.close();
  }
}

class _DeferredPermissions extends RuntimePermissionService {
  final entered = Completer<void>();
  final release = Completer<void>();
  int calls = 0;

  @override
  Future<void> prepareRecording() async {
    calls++;
    if (calls == 1) {
      entered.complete();
      await release.future;
    }
  }
}

class _FakeTrackRecorder implements TrackRecorder {
  final StreamController<TrackRecorderSnapshot> _controller =
      StreamController<TrackRecorderSnapshot>.broadcast();

  TrackRecorderSnapshot _snapshot = const TrackRecorderSnapshot(
    status: TrackRecorderStatus.idle,
    points: [],
    distanceMeters: 0,
    elapsed: Duration.zero,
  );

  @override
  Stream<TrackRecorderSnapshot> get snapshots => _controller.stream;

  BatteryMode mode = BatteryMode.balanced;
  BatteryMode? blockBatteryMode;
  Completer<void>? batteryEntered;
  Completer<void>? batteryRelease;
  int stopCalls = 0;
  Completer<void>? startEntered;
  Completer<void>? startRelease;
  bool failStart = false;
  bool failRestore = false;
  bool failResume = false;
  Completer<void>? resumeEntered;
  Completer<void>? resumeRelease;
  int startCalls = 0;
  Completer<void>? stopEntered;
  Completer<void>? stopRelease;

  @override
  Future<void> setBatteryMode(BatteryMode value) async {
    mode = value;
    if (value == blockBatteryMode) {
      batteryEntered?.complete();
      if (batteryRelease != null) {
        await batteryRelease!.future;
      }
    }
  }

  void emitError(Object error) => _controller.addError(error);

  void emit(TrackRecorderSnapshot snapshot) {
    _snapshot = snapshot;
    _controller.add(snapshot);
  }

  @override
  Future<void> start() async {
    startCalls++;
    emit(
      const TrackRecorderSnapshot(
        status: TrackRecorderStatus.recording,
        points: [],
        distanceMeters: 0,
        elapsed: Duration.zero,
      ),
    );
    startEntered?.complete();
    if (startRelease != null) await startRelease!.future;
    if (failStart) throw StateError('fixture recorder start failure');
  }

  @override
  Future<void> restore(TrackRecorderSnapshot snapshot) async {
    if (failRestore) throw StateError('fixture recovery failure');
    emit(
      TrackRecorderSnapshot(
        status: TrackRecorderStatus.paused,
        points: snapshot.points,
        distanceMeters: snapshot.distanceMeters,
        ascentMeters: snapshot.ascentMeters,
        elapsed: snapshot.elapsed,
      ),
    );
  }

  @override
  Future<void> pause() async {
    emit(
      TrackRecorderSnapshot(
        status: TrackRecorderStatus.paused,
        points: _snapshot.points,
        distanceMeters: _snapshot.distanceMeters,
        ascentMeters: _snapshot.ascentMeters,
        elapsed: _snapshot.elapsed,
      ),
    );
  }

  @override
  Future<void> resume() async {
    emit(
      TrackRecorderSnapshot(
        status: TrackRecorderStatus.recording,
        points: _snapshot.points,
        distanceMeters: _snapshot.distanceMeters,
        ascentMeters: _snapshot.ascentMeters,
        elapsed: _snapshot.elapsed,
      ),
    );
    resumeEntered?.complete();
    if (resumeRelease != null) await resumeRelease!.future;
    if (failResume) {
      await pause();
      throw StateError('fixture resume failure');
    }
  }

  @override
  Future<TrackRecorderSnapshot> stop() async {
    stopCalls++;
    stopEntered?.complete();
    if (stopRelease != null) await stopRelease!.future;
    final completed = TrackRecorderSnapshot(
      status: TrackRecorderStatus.completed,
      points: _snapshot.points,
      distanceMeters: _snapshot.distanceMeters,
      ascentMeters: _snapshot.ascentMeters,
      elapsed: _snapshot.elapsed,
    );
    emit(completed);
    return completed;
  }

  @override
  Future<void> dispose() => _controller.close();
}
