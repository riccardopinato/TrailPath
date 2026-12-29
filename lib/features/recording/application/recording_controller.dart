import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trail_path/core/database/app_database.dart';
import 'package:trail_path/core/database/database_providers.dart';
import 'package:trail_path/core/domain/battery_policy.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/services/service_contracts.dart';
import 'package:trail_path/core/services/service_providers.dart';
import 'package:trail_path/features/outdoor/application/battery_mode_controller.dart';

final recordingControllerProvider =
    NotifierProvider<RecordingController, RecordingState>(
      RecordingController.new,
    );

class RecordingState {
  const RecordingState({
    this.snapshot = const TrackRecorderSnapshot(
      status: TrackRecorderStatus.idle,
      points: [],
      distanceMeters: 0,
      elapsed: Duration.zero,
    ),
    this.profile = RouteProfile.hiking,
    this.activityId,
    this.hasRecoveredDraft = false,
    this.isCheckingRecovery = false,
    this.isFinishing = false,
    this.pendingName,
    String? error,
    this.draftPersistenceError,
  }) : _operationError = error;

  final TrackRecorderSnapshot snapshot;
  final RouteProfile profile;
  final String? activityId;
  final bool hasRecoveredDraft;
  final bool isCheckingRecovery;
  final bool isFinishing;
  final String? pendingName;
  final String? _operationError;
  final String? draftPersistenceError;

  // A new GPS/ticker snapshot cannot acknowledge a failed disk write.
  // Keep the storage warning distinct from transient operation errors.
  String? get error {
    final operation = _operationError;
    final storage = draftPersistenceError;
    if (operation == null) return storage;
    if (storage == null) return operation;
    return '$operation\n$storage';
  }

  bool get isActive =>
      snapshot.status == TrackRecorderStatus.recording ||
      snapshot.status == TrackRecorderStatus.paused;

  bool get hasPendingSave =>
      activityId != null && snapshot.status == TrackRecorderStatus.completed;

  RecordingState copyWith({
    TrackRecorderSnapshot? snapshot,
    RouteProfile? profile,
    String? activityId,
    bool clearActivityId = false,
    bool? hasRecoveredDraft,
    bool? isCheckingRecovery,
    bool? isFinishing,
    String? pendingName,
    String? error,
    bool clearError = false,
    String? draftPersistenceError,
    bool clearDraftPersistenceError = false,
  }) {
    return RecordingState(
      snapshot: snapshot ?? this.snapshot,
      profile: profile ?? this.profile,
      activityId: clearActivityId ? null : activityId ?? this.activityId,
      hasRecoveredDraft: hasRecoveredDraft ?? this.hasRecoveredDraft,
      isCheckingRecovery: isCheckingRecovery ?? this.isCheckingRecovery,
      isFinishing: isFinishing ?? this.isFinishing,
      pendingName: pendingName ?? this.pendingName,
      error: clearError ? null : error ?? _operationError,
      draftPersistenceError: clearDraftPersistenceError
          ? null
          : draftPersistenceError ?? this.draftPersistenceError,
    );
  }
}

class RecordingController extends Notifier<RecordingState> {
  StreamSubscription<TrackRecorderSnapshot>? _subscription;
  Future<void> _persistChain = Future<void>.value();
  DateTime? _lastPersistedAt;
  int _lastPersistedPointCount = 0;
  TrackRecorderStatus? _lastPersistedStatus;
  bool _recoveryChecked = false;
  bool _starting = false;
  bool _recordingTransition = false;
  bool _suspendAutosave = false;
  String? _activeDraftId;
  // A native resume can emit recording then roll back to paused before its
  // Future fails. Its queued snapshots must not erase the failure or admit
  // a recording UI until the user explicitly retries that same draft.
  String? _failedResumeDraftId;
  BatteryMode? _deferredBatteryMode;
  int _batteryApplicationEpoch = 0;
  late TrackRecorder _recorder;
  late AppDatabase _database;

  @override
  RecordingState build() {
    _recorder = ref.read(trackRecorderProvider);
    _database = ref.read(appDatabaseProvider);
    ref.listen(batteryModeProvider, (previous, next) {
      next.whenData((mode) {
        if (_starting || _recordingTransition || state.isFinishing) {
          // Native rebind increments the recorder session. Do not let a
          // battery preference supersede a start/resume/stop in flight.
          _deferredBatteryMode = mode;
        } else if (state.isActive) {
          unawaited(_applyBatteryMode(mode));
        }
      });
    });
    ref.onDispose(() {
      _subscription?.cancel();
    });
    return const RecordingState();
  }

  Future<void> _applyBatteryMode(BatteryMode mode) async {
    if (!ref.mounted) return;
    final epoch = ++_batteryApplicationEpoch;
    final activityId = state.activityId;
    try {
      await _recorder.setBatteryMode(mode);
    } on Object catch (error) {
      if (ref.mounted &&
          epoch == _batteryApplicationEpoch &&
          state.activityId == activityId &&
          state.isActive &&
          _failedResumeDraftId != state.activityId) {
        state = state.copyWith(error: error.toString());
      }
    }
  }

  // Consume the latest preference after releasing the native transition.
  // A stalled rebind must never hold pause, finish or discard hostage.
  void _launchDeferredBatteryMode() {
    final mode = _deferredBatteryMode;
    _deferredBatteryMode = null;
    if (mode != null && ref.mounted && state.isActive && !state.isFinishing) {
      unawaited(_applyBatteryMode(mode));
    }
  }

  Future<void> checkRecovery() async {
    if (_recoveryChecked ||
        state.isCheckingRecovery ||
        _recordingTransition ||
        state.isActive ||
        state.hasPendingSave ||
        state.isFinishing ||
        _starting) {
      return;
    }
    state = state.copyWith(isCheckingRecovery: true, clearError: true);

    try {
      final activity = await _database.latestRecoverableActivity();
      if (!ref.mounted) {
        return;
      }
      if (activity == null) {
        _recoveryChecked = true;
        state = state.copyWith(isCheckingRecovery: false);
        return;
      }

      final points = _database.decodeActivityPoints(activity);
      final snapshot = TrackRecorderSnapshot(
        status: TrackRecorderStatus.paused,
        points: points,
        distanceMeters: activity.distanceMeters,
        ascentMeters: activity.ascentMeters,
        elapsed: Duration(seconds: activity.movingSeconds),
      );
      await _recorder.restore(snapshot);
      if (!ref.mounted) {
        return;
      }
      _activeDraftId = activity.id;
      await _bindRecorder(activity.id);
      if (!ref.mounted) {
        return;
      }

      _lastPersistedAt = activity.updatedAt ?? activity.startedAt;
      _lastPersistedPointCount = points.length;
      _lastPersistedStatus = TrackRecorderStatus.paused;
      _recoveryChecked = true;

      state = state.copyWith(
        snapshot: snapshot,
        profile: _profileFromName(activity.profile),
        activityId: activity.id,
        hasRecoveredDraft: true,
        isCheckingRecovery: false,
        clearError: true,
        clearDraftPersistenceError: true,
      );
    } on Object catch (error) {
      _activeDraftId = null;
      if (ref.mounted) {
        state = state.copyWith(
          isCheckingRecovery: false,
          error: error.toString(),
        );
      }
    }
  }

  void setProfile(RouteProfile profile) {
    if (state.isActive ||
        state.hasPendingSave ||
        state.isFinishing ||
        _starting) {
      return;
    }
    state = state.copyWith(profile: profile);
  }

  Future<void> start() async {
    if (state.isActive ||
        state.hasPendingSave ||
        state.isFinishing ||
        state.isCheckingRecovery ||
        _starting ||
        _recordingTransition) {
      return;
    }

    // Never create a newer draft until recovery has been checked successfully.
    // A transient read/restore failure must remain retryable and cannot hide
    // an older unfinished activity behind a newly created draft.
    if (!_recoveryChecked) {
      await checkRecovery();
      if (!ref.mounted ||
          !_recoveryChecked ||
          state.isActive ||
          state.hasPendingSave ||
          state.isFinishing ||
          state.isCheckingRecovery ||
          _starting ||
          _recordingTransition) {
        return;
      }
    }

    // The recorder is still idle while permissions, battery settings and the
    // draft are prepared. Claim this transition before the first async gap.
    _starting = true;
    ++_batteryApplicationEpoch;
    String? activityId;

    try {
      final profile = state.profile;
      final permissions = ref.read(runtimePermissionProvider);
      final batteryModeFuture = ref.read(batteryModeProvider.future);
      // Ask for runtime access before creating a recoverable database draft.
      // This prevents an empty "recovered activity" if Android kills the
      // process while a permission dialog is open.
      await permissions.prepareRecording();
      if (!ref.mounted) {
        return;
      }

      final batteryMode = await batteryModeFuture;
      if (!ref.mounted) {
        return;
      }

      activityId = await _database.createActivityDraft(profile: profile);
      if (!ref.mounted) {
        await _safeDiscardDraft(activityId);
        return;
      }

      _activeDraftId = activityId;
      state = state.copyWith(
        activityId: activityId,
        hasRecoveredDraft: false,
        clearError: true,
        clearDraftPersistenceError: true,
      );

      await _recorder.setBatteryMode(batteryMode);
      if (!ref.mounted) {
        await _safeDiscardDraft(activityId);
        return;
      }

      await _bindRecorder(activityId);
      if (!ref.mounted) {
        await _safeDiscardDraft(activityId);
        return;
      }
      await _recorder.start();
    } on Object catch (error) {
      // Revoke this draft before draining outstanding writes. A failed
      // platform startup cannot carry its snapshot or persistence fault into
      // the next activity, nor allow an old queued update after discard.
      _activeDraftId = null;
      if (ref.mounted) {
        state = RecordingState(profile: state.profile, error: error.toString());
      }
      await _persistChain;
      if (activityId != null) {
        await _safeDiscardDraft(activityId);
      }
      _resetPersistenceState(markRecoveryChecked: false);
    } finally {
      _starting = false;
      _launchDeferredBatteryMode();
    }
  }

  Future<void> pause() async {
    if (state.snapshot.status != TrackRecorderStatus.recording ||
        state.isFinishing ||
        _starting ||
        _recordingTransition) {
      return;
    }
    _recordingTransition = true;
    ++_batteryApplicationEpoch;
    _suspendAutosave = true;
    try {
      final activityId = state.activityId;
      if (activityId != null) {
        // Queue the checkpoint behind existing writes and capture the latest
        // live snapshot at execution, not before waiting for SQLite. Suppress
        // routine writes until the explicit pause transition is complete.
        final confirmed = await _queuePersist(
          activityId: activityId,
          snapshot: () => _asPaused(state.snapshot),
          markCheckpoint: true,
        );
        if (!confirmed || !ref.mounted || _activeDraftId != activityId) {
          return;
        }
      }

      await _recorder.pause();
      if (ref.mounted && activityId != null && _activeDraftId == activityId) {
        // Capture any fixes delivered while the checkpoint was being written.
        // Never allow a late routine recording snapshot to undo this pause.
        await _queuePersist(
          activityId: activityId,
          snapshot: () => _asPaused(state.snapshot),
          markCheckpoint: true,
        );
      }
    } finally {
      _suspendAutosave = false;
      _recordingTransition = false;
      _launchDeferredBatteryMode();
    }
  }

  TrackRecorderSnapshot _asPaused(TrackRecorderSnapshot current) {
    return TrackRecorderSnapshot(
      status: TrackRecorderStatus.paused,
      points: current.points,
      distanceMeters: current.distanceMeters,
      ascentMeters: current.ascentMeters,
      elapsed: current.elapsed,
      currentSpeedMetersPerSecond: current.currentSpeedMetersPerSecond,
      accuracyMeters: current.accuracyMeters,
    );
  }

  Future<void> resume() async {
    if (state.snapshot.status != TrackRecorderStatus.paused ||
        state.isFinishing ||
        _starting ||
        _recordingTransition) {
      return;
    }
    _recordingTransition = true;
    ++_batteryApplicationEpoch;
    final activityId = state.activityId;
    _failedResumeDraftId = null; // Only an explicit retry retires the failure.
    try {
      final permissions = ref.read(runtimePermissionProvider);
      final batteryModeFuture = ref.read(batteryModeProvider.future);
      // A recovered draft must remain explicitly discardable if access or
      // native restart fails. Only a successful resume consumes that state.
      state = state.copyWith(clearError: true);

      try {
        await permissions.prepareRecording();
        if (!ref.mounted) {
          return;
        }
        final batteryMode = await batteryModeFuture;
        if (!ref.mounted) {
          return;
        }
        await _recorder.setBatteryMode(batteryMode);
        if (!ref.mounted) {
          return;
        }
        await _recorder.resume();
        if (ref.mounted) {
          state = state.copyWith(hasRecoveredDraft: false);
        }
      } on Object catch (error) {
        if (ref.mounted) {
          // Native resume rolls back to paused on failure; delivery of its
          // final paused snapshot can lag completion of the Future.
          _failedResumeDraftId = activityId;
          state = state.copyWith(
            snapshot: _asPaused(state.snapshot),
            error: error.toString(),
          );
        }
      }
    } finally {
      _recordingTransition = false;
      _launchDeferredBatteryMode();
    }
  }

  Future<bool> finish(String name) async {
    final activityId = state.activityId;
    if (activityId == null ||
        (!state.isActive && !state.hasPendingSave) ||
        state.isFinishing ||
        _starting ||
        _recordingTransition) {
      return false;
    }

    ++_batteryApplicationEpoch;
    final profile = state.profile;
    final safeName = name.trim().isEmpty ? 'TrailPath activity' : name.trim();
    state = state.copyWith(
      isFinishing: true,
      pendingName: safeName,
      clearError: true,
    );
    try {
      // The exact stopped snapshot remains available after a failed final write.
      // A retry must reuse this ID and must not stop or start the platform again.
      final completed = state.hasPendingSave
          ? state.snapshot
          : await _recorder.stop();
      if (ref.mounted) {
        state = state.copyWith(snapshot: completed);
      }
      await _persistChain;

      if (completed.points.length < 2) {
        await _database.discardActivityDraft(activityId);
        _resetPersistenceState();
        if (ref.mounted) {
          state = RecordingState(profile: profile);
        }
        return false;
      }

      // Persist the final trace as a recoverable draft before the terminal
      // write, so a failed finalization does not leave only an older autosave.
      final confirmed = await _queuePersist(
        activityId: activityId,
        snapshot: () => completed,
      );
      if (!confirmed) {
        throw StateError('Final recording draft was not confirmed.');
      }
      await _database.completeActivity(
        activityId: activityId,
        name: safeName,
        snapshot: completed,
      );

      _resetPersistenceState();
      if (ref.mounted) {
        state = RecordingState(profile: profile);
      }
      return true;
    } on Object catch (error) {
      if (ref.mounted) {
        state = state.copyWith(error: error.toString());
      }
      return false;
    } finally {
      if (ref.mounted && state.isFinishing) {
        state = state.copyWith(isFinishing: false);
      }
      _launchDeferredBatteryMode();
    }
  }

  Future<void> discard() async {
    if (state.activityId == null ||
        state.isCheckingRecovery ||
        state.isFinishing ||
        state.hasPendingSave ||
        _starting ||
        _recordingTransition) {
      return;
    }
    _recordingTransition = true;
    ++_batteryApplicationEpoch;
    _suspendAutosave = true;
    final activityId = state.activityId;
    final profile = state.profile;
    try {
      try {
        if (state.isActive) {
          await _recorder.stop();
        }
      } on Object {
        // Explicitly confirmed discard still applies if the recorder stopped.
      }
      await _persistChain;
      if (activityId != null) {
        await _database.discardActivityDraft(activityId);
      }
      _resetPersistenceState();
      if (ref.mounted) {
        state = RecordingState(profile: profile);
      }
    } on Object catch (error) {
      if (ref.mounted) {
        state = state.copyWith(error: error.toString());
      }
    } finally {
      _suspendAutosave = false;
      _recordingTransition = false;
      _launchDeferredBatteryMode();
    }
  }

  Future<void> _bindRecorder(String activityId) async {
    await _subscription?.cancel();
    if (!ref.mounted) {
      return;
    }
    _subscription = _recorder.snapshots.listen(
      (snapshot) {
        if (!ref.mounted ||
            _activeDraftId != activityId ||
            state.activityId != activityId ||
            state.isFinishing ||
            state.hasPendingSave) {
          return;
        }
        final failedResume = _failedResumeDraftId == activityId;
        if (failedResume && snapshot.status == TrackRecorderStatus.recording) {
          return; // Queued optimistic snapshot from the failed native resume.
        }
        state = state.copyWith(snapshot: snapshot, clearError: !failedResume);
        _scheduleAutosave(snapshot);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (ref.mounted &&
            _activeDraftId == activityId &&
            state.activityId == activityId &&
            !state.isFinishing &&
            !state.hasPendingSave) {
          state = state.copyWith(error: error.toString());
        }
      },
    );
  }

  void _scheduleAutosave(TrackRecorderSnapshot snapshot) {
    final activityId = state.activityId;
    if (_suspendAutosave ||
        activityId == null ||
        snapshot.status == TrackRecorderStatus.idle ||
        snapshot.status == TrackRecorderStatus.completed) {
      return;
    }

    final now = DateTime.now();
    final statusChanged = _lastPersistedStatus != snapshot.status;
    final pointDelta = snapshot.points.length - _lastPersistedPointCount;
    final age = _lastPersistedAt == null
        ? const Duration(days: 1)
        : now.difference(_lastPersistedAt!);

    if (!statusChanged && pointDelta < 3 && age < const Duration(seconds: 5)) {
      return;
    }

    _lastPersistedAt = now;
    _lastPersistedPointCount = snapshot.points.length;
    _lastPersistedStatus = snapshot.status;

    unawaited(_queuePersist(activityId: activityId, snapshot: () => snapshot));
  }

  /// Serialize all draft updates and acknowledge only an actual matching row.
  /// Evaluate the snapshot supplier inside the queue for transition barriers.
  Future<bool> _queuePersist({
    required String activityId,
    required TrackRecorderSnapshot Function() snapshot,
    bool markCheckpoint = false,
  }) {
    final write = _persistChain.then((_) async {
      if (_activeDraftId != activityId) return false;
      try {
        final persistedSnapshot = snapshot();
        final confirmed = await _database.updateActivityDraft(
          activityId: activityId,
          snapshot: persistedSnapshot,
        );
        if (!confirmed) {
          throw StateError('Activity draft no longer exists or is completed.');
        }
        if (_activeDraftId == activityId) {
          // Explicit pause checkpoints bypass the regular scheduler while
          // autosaves are suspended. Only their successful same-draft ack
          // advances this marker, so immediate Resume is a status change.
          if (markCheckpoint) {
            _lastPersistedAt = DateTime.now();
            _lastPersistedPointCount = persistedSnapshot.points.length;
            _lastPersistedStatus = persistedSnapshot.status;
          }
          if (ref.mounted &&
              state.activityId == activityId &&
              state.draftPersistenceError != null) {
            state = state.copyWith(clearDraftPersistenceError: true);
          }
        }
        return true;
      } on Object catch (error) {
        if (ref.mounted &&
            _activeDraftId == activityId &&
            state.activityId == activityId) {
          state = state.copyWith(
            draftPersistenceError: 'Draft autosave not confirmed: $error',
          );
        }
        return false;
      }
    });
    _persistChain = write.then<void>((_) {});
    return write;
  }

  Future<void> _safeDiscardDraft(String activityId) async {
    try {
      await _database.discardActivityDraft(activityId);
    } on Object {
      // Best effort cleanup if the owning provider/container is shutting down.
    }
  }

  void _resetPersistenceState({bool markRecoveryChecked = false}) {
    _activeDraftId = null;
    _lastPersistedAt = null;
    _lastPersistedPointCount = 0;
    _lastPersistedStatus = null;
    _persistChain = Future<void>.value();
    _recoveryChecked = markRecoveryChecked;
  }
}

RouteProfile _profileFromName(String value) {
  for (final profile in RouteProfile.values) {
    if (profile.name == value) {
      return profile;
    }
  }
  return RouteProfile.hiking;
}
