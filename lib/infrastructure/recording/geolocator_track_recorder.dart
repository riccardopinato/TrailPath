import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trail_path/core/domain/battery_policy.dart';
import 'package:trail_path/core/domain/geo_math.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/services/service_contracts.dart';

class GeolocatorTrackRecorder implements TrackRecorder {
  GeolocatorTrackRecorder({
    Future<bool> Function()? isLocationServiceEnabled,
    Future<LocationPermission> Function()? checkPermission,
    Future<LocationPermission> Function()? requestPermission,
    Stream<Position> Function(LocationSettings)? positionStream,
    Duration Function()? monotonicNow,
    DateTime Function()? wallNow,
  }) : _monotonicNow = monotonicNow ?? _startMonotonicClock(),
       _wallNow = wallNow ?? DateTime.now,
       _isLocationServiceEnabled =
           isLocationServiceEnabled ?? Geolocator.isLocationServiceEnabled,
       _checkPermission = checkPermission ?? Geolocator.checkPermission,
       _requestPermission = requestPermission ?? Geolocator.requestPermission,
       _positionStream =
           positionStream ??
           ((settings) =>
               Geolocator.getPositionStream(locationSettings: settings));

  // Elapsed recording time is process-monotonic; wall time is reserved for
  // the GPS sample freshness boundary on resume.
  final Duration Function() _monotonicNow;
  final DateTime Function() _wallNow;

  static Duration Function() _startMonotonicClock() {
    final clock = Stopwatch()..start();
    return () => clock.elapsed;
  }

  final Future<bool> Function() _isLocationServiceEnabled;
  final Future<LocationPermission> Function() _checkPermission;
  final Future<LocationPermission> Function() _requestPermission;
  final Stream<Position> Function(LocationSettings) _positionStream;

  final StreamController<TrackRecorderSnapshot> _controller =
      StreamController<TrackRecorderSnapshot>.broadcast();

  StreamSubscription<Position>? _positionSubscription;
  Future<void> _positionCleanup = Future<void>.value();
  Object? _positionCleanupError;
  StackTrace? _positionCleanupStack;
  Timer? _ticker;

  TrackRecorderStatus _status = TrackRecorderStatus.idle;
  final List<GeoPoint> _points = <GeoPoint>[];
  GeoPoint? _segmentAnchor;
  DateTime? _resumedAt;
  double _distanceMeters = 0;
  double _ascentMeters = 0;
  Duration _elapsedBase = Duration.zero;
  Duration? _activeStartedAt;
  double? _currentSpeedMetersPerSecond;
  double? _accuracyMeters;
  BatteryMode _batteryMode = BatteryMode.balanced;
  bool _disposed = false;
  int _session = 0;

  @override
  Stream<TrackRecorderSnapshot> get snapshots => _controller.stream;

  @override
  Future<void> setBatteryMode(BatteryMode mode) async {
    if (_disposed || _batteryMode == mode) {
      return;
    }
    _batteryMode = mode;
    if (_status == TrackRecorderStatus.recording) {
      final session = ++_session;
      try {
        await _detachPositionStream();
        _requirePositionCleanup();
        if (_isCurrent(session) && _status == TrackRecorderStatus.recording) {
          await _startPositionStream(session);
        }
      } on Object catch (error, stackTrace) {
        await _interruptPositionStream(session, error, stackTrace);
      }
    }
  }

  @override
  Future<void> start() async {
    _ensureUsable();
    final session = ++_session;
    await _cancelStreams();
    if (!_isCurrent(session)) {
      return;
    }
    _requirePositionCleanup();

    _points.clear();
    _segmentAnchor = null;
    _resumedAt = null;
    _distanceMeters = 0;
    _ascentMeters = 0;
    _elapsedBase = Duration.zero;
    _currentSpeedMetersPerSecond = null;
    _accuracyMeters = null;
    _status = TrackRecorderStatus.recording;
    _activeStartedAt = _monotonicNow();
    _emit();
    _startTicker();

    try {
      await _startPositionStream(session);
    } on Object {
      if (_isCurrent(session)) {
        ++_session;
        await _cancelStreams();
        _status = TrackRecorderStatus.idle;
        _activeStartedAt = null;
        _emit();
      }
      rethrow;
    }
  }

  @override
  Future<void> restore(TrackRecorderSnapshot snapshot) async {
    _ensureUsable();
    final session = ++_session;
    await _cancelStreams();
    if (!_isCurrent(session)) {
      return;
    }

    _points
      ..clear()
      ..addAll(snapshot.points);
    _segmentAnchor = null;
    _resumedAt = null;
    _distanceMeters = snapshot.distanceMeters;
    _ascentMeters = snapshot.ascentMeters;
    _elapsedBase = snapshot.elapsed;
    _currentSpeedMetersPerSecond = snapshot.currentSpeedMetersPerSecond;
    _accuracyMeters = snapshot.accuracyMeters;
    _activeStartedAt = null;
    _status = TrackRecorderStatus.paused;
    _emit();
    _emitPositionCleanupError();
  }

  @override
  Future<void> pause() async {
    if (_disposed || _status != TrackRecorderStatus.recording) {
      return;
    }
    final session = ++_session;
    _captureElapsed();
    _status = TrackRecorderStatus.paused;
    _segmentAnchor = null;
    await _cancelStreams();
    if (_isCurrent(session) && _status == TrackRecorderStatus.paused) {
      _emit();
      _emitPositionCleanupError();
    }
  }

  @override
  Future<void> resume() async {
    _ensureUsable();
    if (_status != TrackRecorderStatus.paused) {
      return;
    }

    final session = ++_session;
    await _positionCleanup;
    if (!_isCurrent(session) || _status != TrackRecorderStatus.paused) {
      return;
    }
    _requirePositionCleanup();
    _status = TrackRecorderStatus.recording;
    _activeStartedAt = _monotonicNow();
    // A resumed stream starts a new measured segment. Native providers may
    // deliver a cached fix from the paused interval before a fresh position.
    _segmentAnchor = null;
    _resumedAt = _wallNow();
    _emit();
    _startTicker();

    try {
      await _startPositionStream(session);
    } on Object {
      // A newer rebind/stop owns the native session; its state and fixes must
      // not be replaced by an obsolete resume failure.
      if (!_isCurrent(session)) return;
      final rollback = ++_session;
      _captureElapsed();
      _status = TrackRecorderStatus.paused;
      _segmentAnchor = null;
      await _cancelStreams();
      if (!_isCurrent(rollback) || _status != TrackRecorderStatus.paused) {
        return;
      }
      _emit();
      rethrow;
    }
  }

  @override
  Future<TrackRecorderSnapshot> stop() async {
    ++_session;
    if (_status == TrackRecorderStatus.recording) {
      _captureElapsed();
    }
    _status = TrackRecorderStatus.stopping;
    await _cancelStreams();

    final completed = _snapshot(TrackRecorderStatus.completed);
    if (!_controller.isClosed) {
      _controller.add(completed);
    }
    _status = TrackRecorderStatus.idle;
    _activeStartedAt = null;
    return completed;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    ++_session;
    await _cancelStreams();
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  Future<void> _startPositionStream(int session) async {
    await _positionCleanup;
    if (!_isCurrent(session)) {
      return;
    }

    _requirePositionCleanup();
    final serviceEnabled = await _isLocationServiceEnabled();
    if (!_isCurrent(session)) {
      return;
    }
    if (!serviceEnabled) {
      throw const TrackRecorderException('Location services are disabled.');
    }

    var permission = await _checkPermission();
    if (!_isCurrent(session)) {
      return;
    }
    if (permission == LocationPermission.denied) {
      permission = await _requestPermission();
    }
    if (!_isCurrent(session)) {
      return;
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const TrackRecorderException('Location permission is not granted.');
    }

    final settings = _locationSettings();
    if (!_isCurrent(session)) {
      return;
    }

    _positionSubscription = _positionStream(settings).listen(
      (position) {
        if (_isCurrent(session)) {
          _onPosition(position);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        unawaited(_interruptPositionStream(session, error, stackTrace));
      },
      onDone: () {
        unawaited(
          _interruptPositionStream(
            session,
            const TrackRecorderException('Location updates stopped.'),
            StackTrace.current,
          ),
        );
      },
    );
  }

  /// A failed or ended location stream is not active GPS recording. Stop the
  /// timer immediately, preserve the trace, and expose an explicit Resume
  /// path. An old subscription must not interrupt a newer recording session.
  Future<void> _interruptPositionStream(
    int session,
    Object error,
    StackTrace stackTrace,
  ) async {
    if (!_isCurrent(session) || _status != TrackRecorderStatus.recording) {
      return;
    }
    final interrupted = ++_session;
    _captureElapsed();
    _status = TrackRecorderStatus.paused;
    _segmentAnchor = null;
    _currentSpeedMetersPerSecond = null;
    _accuracyMeters = null;
    // Detach and stop ticking synchronously. Publish the pause and error
    // immediately, even if native cancellation takes time. Resume/stop wait
    // for the interrupted subscription's cleanup before starting another.
    final cleanupAlreadyFailed = _positionCleanupError != null;
    final cleanup = _cancelStreams();
    _emit();
    if (!_controller.isClosed) {
      _controller.addError(error, stackTrace);
    }
    await cleanup;
    if (_isCurrent(interrupted) &&
        !cleanupAlreadyFailed &&
        _positionCleanupError != null) {
      _emitPositionCleanupError();
    }
  }

  LocationSettings _locationSettings() {
    final policy = batteryModePolicy(_batteryMode);
    final accuracy = _accuracy(policy.accuracy);

    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: accuracy,
        distanceFilter: policy.distanceFilterMeters,
        intervalDuration: policy.interval,
        useMSLAltitude: true,
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: 'TrailPath · registrazione attiva',
          notificationText:
              'La traccia GPS continua anche con TrailPath in background.',
          enableWakeLock: policy.keepCpuAwake,
          setOngoing: true,
        ),
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: accuracy,
        activityType: ActivityType.fitness,
        distanceFilter: policy.distanceFilterMeters,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }

    return LocationSettings(
      accuracy: accuracy,
      distanceFilter: policy.distanceFilterMeters,
    );
  }

  LocationAccuracy _accuracy(GpsAccuracyPreset preset) {
    return switch (preset) {
      GpsAccuracyPreset.navigation => LocationAccuracy.bestForNavigation,
      GpsAccuracyPreset.high => LocationAccuracy.high,
      GpsAccuracyPreset.medium => LocationAccuracy.medium,
    };
  }

  void _onPosition(Position position) {
    if (_disposed || _status != TrackRecorderStatus.recording) {
      return;
    }

    final resumedAt = _resumedAt;
    if (resumedAt != null && position.timestamp.isBefore(resumedAt)) {
      return;
    }
    final previousTimestamp = _segmentAnchor?.timestamp;
    if (previousTimestamp != null &&
        !position.timestamp.isAfter(previousTimestamp)) {
      return;
    }

    // Reject malformed native fixes before they can contaminate the trace,
    // metrics, or persisted snapshots. Stale fixes were already ignored above.
    if (!position.latitude.isFinite ||
        position.latitude < -90 ||
        position.latitude > 90 ||
        !position.longitude.isFinite ||
        position.longitude < -180 ||
        position.longitude > 180 ||
        !position.accuracy.isFinite ||
        position.accuracy < 0) {
      _accuracyMeters = null;
      _currentSpeedMetersPerSecond = null;
      _emit();
      return;
    }

    _accuracyMeters = position.accuracy;
    _currentSpeedMetersPerSecond =
        position.speed.isFinite && position.speed >= 0 ? position.speed : null;

    final policy = batteryModePolicy(_batteryMode);
    if (position.accuracy > policy.maxAcceptedAccuracyMeters) {
      _emit();
      return;
    }

    final next = GeoPoint(
      latitude: position.latitude,
      longitude: position.longitude,
      elevationMeters: position.altitude.isFinite ? position.altitude : null,
      timestamp: position.timestamp,
    );

    final previous = _segmentAnchor;
    if (previous != null) {
      final segmentDistance = haversineMeters(previous, next);

      if (segmentDistance < policy.minimumSegmentMeters) {
        _emit();
        return;
      }

      final seconds = next.timestamp != null && previous.timestamp != null
          ? next.timestamp!.difference(previous.timestamp!).inMilliseconds /
                1000
          : null;
      if (seconds != null && seconds > 0 && segmentDistance / seconds > 55) {
        _emit();
        return;
      }

      _distanceMeters += segmentDistance;

      final previousElevation = previous.elevationMeters;
      final currentElevation = next.elevationMeters;
      if (previousElevation != null && currentElevation != null) {
        final delta = currentElevation - previousElevation;
        if (delta >= 2) {
          _ascentMeters += delta;
        }
      }
    }

    _points.add(next);
    _segmentAnchor = next;
    _emit();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_disposed && _status == TrackRecorderStatus.recording) {
        _emit();
      }
    });
  }

  Duration _activeElapsedSince(Duration startedAt) {
    final elapsed = _monotonicNow() - startedAt;
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  void _captureElapsed() {
    final startedAt = _activeStartedAt;
    if (startedAt != null) {
      _elapsedBase += _activeElapsedSince(startedAt);
    }
    _activeStartedAt = null;
  }

  Duration get _elapsed {
    final startedAt = _activeStartedAt;
    if (_status == TrackRecorderStatus.recording && startedAt != null) {
      return _elapsedBase + _activeElapsedSince(startedAt);
    }
    return _elapsedBase;
  }

  TrackRecorderSnapshot _snapshot([TrackRecorderStatus? status]) {
    return TrackRecorderSnapshot(
      status: status ?? _status,
      points: List<GeoPoint>.unmodifiable(_points),
      distanceMeters: _distanceMeters,
      ascentMeters: _ascentMeters,
      elapsed: _elapsed,
      currentSpeedMetersPerSecond: _currentSpeedMetersPerSecond,
      accuracyMeters: _accuracyMeters,
    );
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(_snapshot());
    }
  }

  Future<void> _cancelStreams() {
    _ticker?.cancel();
    _ticker = null;
    return _detachPositionStream();
  }

  /// All transitions share one cleanup fence, including a rebind that has
  /// already detached its subscription but is still awaiting native cancel.
  /// A failed cancel is sticky: no new GPS watcher is admitted in this
  /// recorder instance, but the captured trace can still be saved or discarded.
  Future<void> _detachPositionStream() {
    final subscription = _positionSubscription;
    _positionSubscription = null;
    if (subscription != null) {
      _positionCleanup = _positionCleanup.then((_) async {
        try {
          await subscription.cancel();
        } on Object catch (error, stackTrace) {
          _positionCleanupError ??= error;
          _positionCleanupStack ??= stackTrace;
        }
      });
    }
    return _positionCleanup;
  }

  void _requirePositionCleanup() {
    final error = _positionCleanupError;
    if (error != null) {
      throw TrackRecorderException(
        'Location subscription cleanup failed. Restart TrailPath before recording again. ($error)',
      );
    }
  }

  void _emitPositionCleanupError() {
    if (_positionCleanupError == null || _controller.isClosed) return;
    try {
      _requirePositionCleanup();
    } on Object catch (error) {
      _controller.addError(error, _positionCleanupStack);
    }
  }

  bool _isCurrent(int session) => !_disposed && session == _session;

  void _ensureUsable() {
    if (_disposed) {
      throw StateError('Track recorder has been disposed.');
    }
  }
}

class TrackRecorderException implements Exception {
  const TrackRecorderException(this.message);

  final String message;

  @override
  String toString() => 'TrackRecorderException: $message';
}
