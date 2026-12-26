import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/domain/geo_math.dart';
import 'package:trail_path/core/domain/models.dart';

void main() {
  test('pointAlongPolyline returns midpoint by route distance', () {
    final midpoint = pointAlongPolyline(const [
      GeoPoint(latitude: 45.0, longitude: 11.0),
      GeoPoint(latitude: 45.0, longitude: 11.01),
      GeoPoint(latitude: 45.0, longitude: 11.02),
    ]);

    expect(midpoint.latitude, closeTo(45.0, 0.000001));
    expect(midpoint.longitude, closeTo(11.01, 0.0001));
  });

  test('simplifyPolylineForDisplay removes redundant straight-line points', () {
    final points = [
      for (var index = 0; index <= 100; index++)
        GeoPoint(latitude: 45.0, longitude: 11.0 + index * 0.00001),
    ];

    final simplified = simplifyPolylineForDisplay(points);

    expect(simplified, hasLength(2));
    expect(simplified.first, points.first);
    expect(simplified.last, points.last);
  });

  test(
    'simplifyPolylineForDisplay preserves meaningful bends and caps output',
    () {
      final points = <GeoPoint>[
        const GeoPoint(latitude: 45.0, longitude: 11.0),
        const GeoPoint(latitude: 45.0, longitude: 11.01),
        const GeoPoint(latitude: 45.01, longitude: 11.01),
        for (var index = 1; index <= 40; index++)
          GeoPoint(latitude: 45.01 + index * 0.00001, longitude: 11.01),
      ];

      final simplified = simplifyPolylineForDisplay(
        points,
        toleranceMeters: 0.5,
        maxPoints: 8,
      );

      expect(simplified.length, lessThanOrEqualTo(8));
      expect(
        simplified.any(
          (point) =>
              (point.latitude - 45.0).abs() < 0.000001 &&
              (point.longitude - 11.01).abs() < 0.000001,
        ),
        isTrue,
      );
      expect(simplified.first, points.first);
      expect(simplified.last, points.last);
    },
  );

  test('simplifyTraceForRouting preserves corners and caps waypoints', () {
    final trace = <GeoPoint>[
      for (var index = 0; index <= 30; index++)
        GeoPoint(latitude: 45.0, longitude: 11.0 + index * 0.0001),
      for (var index = 1; index <= 30; index++)
        GeoPoint(latitude: 45.0 + index * 0.0001, longitude: 11.003),
    ];

    final simplified = simplifyTraceForRouting(
      trace,
      minSpacingMeters: 0,
      toleranceMeters: 2,
      maxWaypoints: 12,
    );

    expect(simplified.length, lessThanOrEqualTo(12));
    expect(simplified.first, trace.first);
    expect(simplified.last, trace.last);
    expect(
      simplified.any(
        (point) =>
            (point.latitude - 45.0).abs() < 0.000001 &&
            (point.longitude - 11.003).abs() < 0.000001,
      ),
      isTrue,
    );
  });

  test('simplifyTraceForRouting drops dense near-duplicate samples', () {
    final trace = [
      for (var index = 0; index <= 100; index++)
        GeoPoint(latitude: 45.0, longitude: 11.0 + index * 0.000001),
    ];

    final simplified = simplifyTraceForRouting(
      trace,
      minSpacingMeters: 8,
      toleranceMeters: 1,
    );

    expect(simplified.length, lessThan(10));
    expect(simplified.first, trace.first);
    expect(simplified.last, trace.last);
  });

  test('chunkRouteWaypoints overlaps seams without dropping points', () {
    final points = [
      for (var index = 0; index < 47; index++)
        GeoPoint(latitude: 45.0, longitude: 11.0 + index * 0.001),
    ];

    final chunks = chunkRouteWaypoints(points, maxPointsPerChunk: 20);

    expect(chunks, hasLength(3));
    expect(chunks[0], hasLength(20));
    expect(chunks[1], hasLength(20));
    expect(chunks[2], hasLength(9));
    expect(chunks[0].last, same(chunks[1].first));
    expect(chunks[1].last, same(chunks[2].first));

    final reconstructed = <GeoPoint>[
      ...chunks.first,
      for (final chunk in chunks.skip(1)) ...chunk.skip(1),
    ];
    expect(reconstructed, points);
  });

  test('distanceToPolylineMeters rejects presses far from route', () {
    const line = [
      GeoPoint(latitude: 45.0, longitude: 11.0),
      GeoPoint(latitude: 45.0, longitude: 11.02),
    ];

    final near = distanceToPolylineMeters(
      const GeoPoint(latitude: 45.0002, longitude: 11.01),
      line,
    );
    final far = distanceToPolylineMeters(
      const GeoPoint(latitude: 45.002, longitude: 11.01),
      line,
    );

    expect(near, lessThan(60));
    expect(far, greaterThan(60));
  });
  test('planner display keeps every bend when a strict limit needs chunks', () {
    final points = <GeoPoint>[
      for (var index = 0; index < 65; index++)
        GeoPoint(
          latitude: 45 + (index.isEven ? 0 : 0.001),
          longitude: 11 + index * 0.0001,
        ),
    ];
    final before = List<GeoPoint>.of(points);
    final chunks = plannerDisplayPolylineChunks(
      points,
      toleranceMeters: 1.5,
      maxPoints: 8,
    );
    expect(chunks.length, greaterThan(1));
    expect(chunks.every((chunk) => chunk.length <= 8), isTrue);
    for (var index = 1; index < chunks.length; index++) {
      expect(chunks[index].first, same(chunks[index - 1].last));
    }
    final reconstructed = [
      ...chunks.first,
      for (final chunk in chunks.skip(1)) ...chunk.skip(1),
    ];
    expect(reconstructed, orderedEquals(points));
    expect(points, orderedEquals(before));
    expect(() => chunks.first.add(points.first), throwsUnsupportedError);
    expect(() => chunks.add(points), throwsUnsupportedError);
  });

  test(
    'planner display respects metre tolerance and preserves original anchors',
    () {
      final points = [
        for (var index = 0; index < 121; index++)
          GeoPoint(
            latitude: 45 + math.sin(index / 10) * 0.00002,
            longitude: 11 + index * 0.00001,
            timestamp: DateTime.utc(2026, 12, 26).add(Duration(seconds: index)),
          ),
      ];
      final anchor = points[60];
      final chunks = plannerDisplayPolylineChunks(
        points,
        protectedPoints: [anchor.copyWith()],
        toleranceMeters: 1.5,
        maxPoints: 32,
      );
      final simplified = [
        ...chunks.first,
        for (final chunk in chunks.skip(1)) ...chunk.skip(1),
      ];
      expect(simplified.length, lessThan(points.length));
      expect(simplified.first, same(points.first));
      expect(simplified.last, same(points.last));
      expect(simplified.any((point) => identical(point, anchor)), isTrue);
      // Compare every omitted original sample to its own retained bounding
      // segment, not to an unrelated nearby leg of a looping route.
      var start = 0;
      for (final endPoint in simplified.skip(1)) {
        final end = points.indexOf(endPoint, start + 1);
        expect(end, greaterThan(start));
        for (var index = start; index <= end; index++) {
          expect(
            _mercatorSegmentDistance(points[index], points[start], points[end]),
            lessThanOrEqualTo(1.50001),
          );
        }
        start = end;
      }
      expect(start, points.length - 1);
    },
  );

  test('planner display enforces the EPSG:3857 tolerance boundary', () {
    const radius = 6378137.0;
    GeoPoint offset(double metres) => GeoPoint(
      latitude:
          (2 * math.atan(math.exp(metres / radius)) - math.pi / 2) *
          180 /
          math.pi,
      longitude: 0.001,
    );
    const first = GeoPoint(latitude: 0, longitude: 0);
    const last = GeoPoint(latitude: 0, longitude: 0.002);
    final below = offset(1.4995);
    final above = offset(1.5008);
    expect(plannerDisplayPolylineChunks([first, below, last]).single, [
      first,
      last,
    ]);
    expect(plannerDisplayPolylineChunks([first, above, last]).single, [
      first,
      above,
      last,
    ]);
  });

  test('planner display preserves original wrapped or polar paths', () {
    for (final points in [
      const [
        GeoPoint(latitude: 0, longitude: 179.9),
        GeoPoint(latitude: 0, longitude: 0),
        GeoPoint(latitude: 0, longitude: -179.9),
      ],
      const [
        GeoPoint(latitude: 84.9, longitude: 0),
        GeoPoint(latitude: 85.1, longitude: 0.01),
        GeoPoint(latitude: 84.9, longitude: 0.02),
      ],
    ]) {
      final chunks = plannerDisplayPolylineChunks(points);
      expect(chunks, hasLength(1));
      expect(chunks.single, orderedEquals(points));
    }
  });

  test('planner display rejects nonfinite inputs and does not invent routes', () {
    const points = [
      GeoPoint(latitude: 45, longitude: 11),
      GeoPoint(latitude: 45, longitude: 11.01),
    ];
    for (final tolerance in [double.nan, double.infinity, 0.0, -1.0]) {
      expect(
        () => plannerDisplayPolylineChunks(points, toleranceMeters: tolerance),
        throwsArgumentError,
      );
    }
    expect(
      () => plannerDisplayPolylineChunks(points, maxPoints: 1),
      throwsArgumentError,
    );
    expect(plannerDisplayPolylineChunks(const []), isEmpty);
    expect(plannerDisplayPolylineChunks([points.first]), isEmpty);
    // Simulates coordinates received in a release build without model asserts.
    expect(
      plannerDisplayPolylineChunks([points.first, const _NonFinitePoint()]),
      isEmpty,
    );
  });
}

class _NonFinitePoint extends GeoPoint {
  const _NonFinitePoint() : super(latitude: 0, longitude: 0);

  @override
  double get latitude => double.nan;
}

double _mercatorSegmentDistance(GeoPoint p, GeoPoint a, GeoPoint b) {
  const radius = 6378137.0;
  math.Point<double> project(GeoPoint point) {
    final phi = point.latitude * math.pi / 180;
    return math.Point<double>(
      radius * point.longitude * math.pi / 180,
      radius * math.log(math.tan(math.pi / 4 + phi / 2)),
    );
  }

  final ap = project(a);
  final bp = project(b);
  final pp = project(p);
  final dx = bp.x - ap.x;
  final dy = bp.y - ap.y;
  final denominator = dx * dx + dy * dy;
  final t = denominator == 0
      ? 0.0
      : (((pp.x - ap.x) * dx + (pp.y - ap.y) * dy) / denominator).clamp(
          0.0,
          1.0,
        );
  return pp.distanceTo(math.Point<double>(ap.x + dx * t, ap.y + dy * t));
}
