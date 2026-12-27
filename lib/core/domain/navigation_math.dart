import 'dart:math' as math;

import 'package:trail_path/core/domain/geo_math.dart';
import 'package:trail_path/core/domain/models.dart';

class RouteProjection {
  const RouteProjection({
    required this.nearestPoint,
    required this.distanceToRouteMeters,
    required this.progressMeters,
    required this.routeDistanceMeters,
  });

  final GeoPoint nearestPoint;
  final double distanceToRouteMeters;
  final double progressMeters;
  final double routeDistanceMeters;

  double get remainingMeters =>
      math.max(0, routeDistanceMeters - progressMeters);
}

RouteProjection projectPointOnRoute(GeoPoint current, List<GeoPoint> geometry) {
  return _nearestProjection(_routeProjections(current, geometry));
}

RouteProjection _nearestProjection(List<RouteProjection> projections) {
  return projections.reduce(
    (best, candidate) =>
        candidate.distanceToRouteMeters < best.distanceToRouteMeters
        ? candidate
        : best,
  );
}

List<RouteProjection> _routeProjections(
  GeoPoint current,
  List<GeoPoint> geometry,
) {
  if (geometry.length < 2) {
    throw ArgumentError('Route geometry requires at least two points.');
  }

  final cumulative = <double>[0];
  for (var i = 1; i < geometry.length; i++) {
    cumulative.add(
      cumulative.last + haversineMeters(geometry[i - 1], geometry[i]),
    );
  }

  final routeDistance = cumulative.last;
  final projections = <RouteProjection>[];

  for (var i = 1; i < geometry.length; i++) {
    final a = geometry[i - 1];
    final b = geometry[i];
    final projection = _projectOnSegment(current, a, b);
    final progress =
        cumulative[i - 1] + projection.segmentLengthMeters * projection.t;
    projections.add(
      RouteProjection(
        nearestPoint: GeoPoint(
          latitude: a.latitude + (b.latitude - a.latitude) * projection.t,
          longitude: a.longitude + (b.longitude - a.longitude) * projection.t,
          elevationMeters: _interpolateNullable(
            a.elevationMeters,
            b.elevationMeters,
            projection.t,
          ),
        ),
        distanceToRouteMeters: projection.distanceMeters,
        progressMeters: progress.clamp(0.0, routeDistance),
        routeDistanceMeters: routeDistance,
      ),
    );
  }
  return projections;
}

/// Conservative, session-local progress estimate for circular or overlapping
/// geometry. Geometric proximity remains independent of inferred route order;
/// sparse or ambiguous fixes can delay progress rather than jump to a later leg.
class RouteProgressTracker {
  RouteProgressTracker(this.geometry);

  final List<GeoPoint> geometry;
  GeoPoint? _lastFix;
  double? _lastAccuracy;
  double? _progress;
  bool _wasAway = false;

  RouteProjection observe(
    PositionSample sample, {
    required double onRouteMeters,
    required double offRouteMeters,
    required double ambiguityMeters,
    required bool reliable,
  }) {
    final candidates = _routeProjections(sample.point, geometry);
    final nearest = _nearestProjection(candidates);
    final uncertainty = math.min(
      60.0,
      math.max(5.0, ambiguityMeters + sample.accuracyMeters),
    );
    if (reliable && nearest.distanceToRouteMeters <= onRouteMeters) {
      final plausible = candidates.where(
        (candidate) =>
            candidate.distanceToRouteMeters <=
                nearest.distanceToRouteMeters + uncertainty &&
            candidate.distanceToRouteMeters <=
                onRouteMeters + sample.accuracyMeters,
      );
      final earliest = plausible.reduce(
        (a, b) => a.progressMeters <= b.progressMeters ? a : b,
      );
      final latest = plausible.reduce(
        (a, b) => a.progressMeters >= b.progressMeters ? a : b,
      );
      final ambiguous =
          latest.progressMeters - earliest.progressMeters >
          math.min(60.0, nearest.routeDistanceMeters * 0.25);
      final previous = _progress;
      if (previous == null || !ambiguous) {
        // Start on the earlier plausible leg, but re-anchor normally when
        // only one route section is plausible, including after a GPS gap.
        _accept(sample, ambiguous ? earliest : nearest);
      } else if (!_wasAway) {
        final lastFix = _lastFix!;
        final movement = haversineMeters(lastFix, sample.point);
        final meaningfulMovement = math.max(
          5.0,
          _lastAccuracy! + sample.accuracyMeters,
        );
        // Overlapping legs cannot be distinguished from stationary GPS noise
        // when the two fixes' uncertainty radii overlap. Keep the same anchor
        // so small consecutive fixes do not accumulate artificial movement.
        if (movement > meaningfulMovement) {
          final allowance = movement * 2 + uncertainty;
          final expected = previous + movement;
          RouteProjection? selected;
          var bestError = double.infinity;
          for (final candidate in plausible) {
            if ((candidate.progressMeters - previous).abs() > allowance) {
              continue;
            }
            final error = (candidate.progressMeters - expected).abs();
            if (error < bestError) {
              selected = candidate;
              bestError = error;
            }
          }
          // If the movement cannot explain the candidate, retain the previous
          // estimate and anchor rather than guessing a later route leg.
          if (selected != null) {
            _accept(sample, selected);
          }
        }
      }
    } else if (reliable && nearest.distanceToRouteMeters >= offRouteMeters) {
      _wasAway = true;
    }

    return RouteProjection(
      nearestPoint: nearest.nearestPoint,
      distanceToRouteMeters: nearest.distanceToRouteMeters,
      progressMeters: _progress ?? 0,
      routeDistanceMeters: nearest.routeDistanceMeters,
    );
  }

  void _accept(PositionSample sample, RouteProjection projection) {
    _progress = projection.progressMeters;
    _lastFix = sample.point;
    _lastAccuracy = sample.accuracyMeters;
    _wasAway = false;
  }
}

double? _interpolateNullable(double? a, double? b, double t) {
  if (a == null || b == null) {
    return null;
  }
  return a + (b - a) * t;
}

class _SegmentProjection {
  const _SegmentProjection({
    required this.t,
    required this.distanceMeters,
    required this.segmentLengthMeters,
  });

  final double t;
  final double distanceMeters;
  final double segmentLengthMeters;
}

_SegmentProjection _projectOnSegment(GeoPoint current, GeoPoint a, GeoPoint b) {
  const metersPerLatDegree = 111320.0;
  final referenceLat =
      (current.latitude + a.latitude + b.latitude) / 3 * math.pi / 180;
  final metersPerLonDegree = metersPerLatDegree * math.cos(referenceLat);

  double x(double longitude) =>
      (longitude - current.longitude) * metersPerLonDegree;
  double y(double latitude) =>
      (latitude - current.latitude) * metersPerLatDegree;

  final ax = x(a.longitude);
  final ay = y(a.latitude);
  final bx = x(b.longitude);
  final by = y(b.latitude);

  final dx = bx - ax;
  final dy = by - ay;
  final lengthSquared = dx * dx + dy * dy;
  final length = math.sqrt(lengthSquared);

  if (lengthSquared <= 0.0001) {
    return _SegmentProjection(
      t: 0,
      distanceMeters: math.sqrt(ax * ax + ay * ay),
      segmentLengthMeters: 0,
    );
  }

  final rawT = -(ax * dx + ay * dy) / lengthSquared;
  final t = rawT.clamp(0.0, 1.0);
  final px = ax + dx * t;
  final py = ay + dy * t;

  return _SegmentProjection(
    t: t,
    distanceMeters: math.sqrt(px * px + py * py),
    segmentLengthMeters: length,
  );
}
