import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/infrastructure/location/geolocator_location_engine.dart';

final _timestamp = DateTime.utc(2026, 12, 28);

Position _position({
  double latitude = 45,
  double longitude = 11,
  double accuracy = 5,
  double altitude = 100,
  double speed = 2,
  double heading = 90,
}) => Position(
  latitude: latitude,
  longitude: longitude,
  accuracy: accuracy,
  altitude: altitude,
  timestamp: _timestamp,
  altitudeAccuracy: 1,
  speed: speed,
  speedAccuracy: 1,
  heading: heading,
  headingAccuracy: 1,
);

List<Position> _malformed() => [
  _position(latitude: double.nan),
  _position(latitude: double.infinity),
  _position(latitude: -90.01),
  _position(latitude: 90.01),
  _position(longitude: double.nan),
  _position(longitude: double.negativeInfinity),
  _position(longitude: -180.01),
  _position(longitude: 180.01),
  _position(accuracy: double.nan),
  _position(accuracy: double.infinity),
  _position(accuracy: -1),
];

void main() {
  test('native malformed fixes are rejected before creating domain points', () {
    for (final fix in _malformed()) {
      expect(GeolocatorLocationEngine.sampleFromNativeFix(fix), isNull);
    }
    for (final latitude in [-90.0, 90.0]) {
      for (final longitude in [-180.0, 180.0]) {
        final fix = _position(
          latitude: latitude,
          longitude: longitude,
          accuracy: 0,
        );
        final sample = GeolocatorLocationEngine.sampleFromNativeFix(fix)!;
        expect(sample.point.latitude, latitude);
        expect(sample.point.longitude, longitude);
        expect(sample.accuracyMeters, 0);
        expect(sample.point.timestamp, _timestamp);
        expect(sample.point.elevationMeters, 100);
        expect(sample.speedMetersPerSecond, 2);
        expect(sample.headingDegrees, 90);
      }
    }
  });

  test('nonfinite optional metadata is normalized without dropping fix', () {
    final sample = GeolocatorLocationEngine.sampleFromNativeFix(
      _position(
        altitude: double.nan,
        heading: double.infinity,
        speed: -1,
      ),
    )!;
    expect(sample.point.elevationMeters, isNull);
    expect(sample.headingDegrees, isNull);
    expect(sample.speedMetersPerSecond, isNull);
  });

  test('watch conversion preserves real errors and valid fixes', () async {
    final feed = StreamController<Position>();
    final values = <PositionSample>[];
    final errors = <Object>[];
    final complete = Completer<void>();
    final subscription = GeolocatorLocationEngine.samplesFromNativeStream(
      feed.stream,
    ).listen(
      values.add,
      onError: (Object error) => errors.add(error),
      onDone: complete.complete,
    );
    addTearDown(subscription.cancel);
    feed.add(_position());
    for (final fix in _malformed()) {
      feed.add(fix);
    }
    final fault = StateError('native source error');
    feed.addError(fault);
    feed.add(_position(latitude: 45.001));
    await feed.close();
    await complete.future;

    expect(values, hasLength(2));
    expect(values.first.point.latitude, 45);
    expect(values.last.point.latitude, 45.001);
    expect(errors, [fault]);
  });
}
