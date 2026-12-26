import 'dart:math' as math;

import 'package:trail_path/core/domain/models.dart';

double calculateRouteDistanceMeters(List<GeoPoint> points) {
  if (points.length < 2) {
    return 0;
  }

  var total = 0.0;
  for (var index = 1; index < points.length; index++) {
    total += haversineMeters(points[index - 1], points[index]);
  }
  return total;
}

double haversineMeters(GeoPoint a, GeoPoint b) {
  const earthRadiusMeters = 6371008.8;
  final lat1 = _degreesToRadians(a.latitude);
  final lat2 = _degreesToRadians(b.latitude);
  final deltaLat = _degreesToRadians(b.latitude - a.latitude);
  final deltaLon = _degreesToRadians(b.longitude - a.longitude);

  final sinLat = math.sin(deltaLat / 2);
  final sinLon = math.sin(deltaLon / 2);
  final h = sinLat * sinLat + math.cos(lat1) * math.cos(lat2) * sinLon * sinLon;
  final arc = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  return earthRadiusMeters * arc;
}

double bearingDegrees(GeoPoint from, GeoPoint to) {
  final lat1 = _degreesToRadians(from.latitude);
  final lat2 = _degreesToRadians(to.latitude);
  final deltaLon = _degreesToRadians(to.longitude - from.longitude);

  final y = math.sin(deltaLon) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(deltaLon);
  final bearing = math.atan2(y, x) * 180 / math.pi;
  return normalizeDegrees(bearing);
}

double normalizeDegrees(double degrees) {
  final normalized = degrees % 360;
  return normalized < 0 ? normalized + 360 : normalized;
}

GeoPoint pointAlongPolyline(List<GeoPoint> points, {double fraction = 0.5}) {
  if (points.isEmpty) {
    throw ArgumentError.value(points, 'points', 'Polyline cannot be empty.');
  }
  if (points.length == 1) {
    return points.first;
  }

  final targetFraction = fraction.clamp(0.0, 1.0);
  final total = calculateRouteDistanceMeters(points);
  if (total <= 0) {
    return points.first;
  }

  final target = total * targetFraction;
  var travelled = 0.0;
  for (var index = 1; index < points.length; index++) {
    final from = points[index - 1];
    final to = points[index];
    final segment = haversineMeters(from, to);
    if (segment <= 0) {
      continue;
    }

    if (travelled + segment >= target) {
      final local = ((target - travelled) / segment).clamp(0.0, 1.0);
      final elevation =
          from.elevationMeters != null && to.elevationMeters != null
          ? from.elevationMeters! +
                (to.elevationMeters! - from.elevationMeters!) * local
          : null;
      return GeoPoint(
        latitude: from.latitude + (to.latitude - from.latitude) * local,
        longitude: from.longitude + (to.longitude - from.longitude) * local,
        elevationMeters: elevation,
      );
    }
    travelled += segment;
  }

  return points.last;
}

double distanceToPolylineMeters(GeoPoint point, List<GeoPoint> polyline) {
  if (polyline.isEmpty) {
    return double.infinity;
  }
  if (polyline.length == 1) {
    return haversineMeters(point, polyline.first);
  }

  const earthRadiusMeters = 6371008.8;
  final latitudeScale = earthRadiusMeters * math.pi / 180;
  final longitudeScale =
      latitudeScale * math.cos(_degreesToRadians(point.latitude));
  var best = double.infinity;

  for (var index = 1; index < polyline.length; index++) {
    final a = polyline[index - 1];
    final b = polyline[index];
    final ax = (a.longitude - point.longitude) * longitudeScale;
    final ay = (a.latitude - point.latitude) * latitudeScale;
    final bx = (b.longitude - point.longitude) * longitudeScale;
    final by = (b.latitude - point.latitude) * latitudeScale;
    final dx = bx - ax;
    final dy = by - ay;
    final lengthSquared = dx * dx + dy * dy;

    final t = lengthSquared <= 0
        ? 0.0
        : (-(ax * dx + ay * dy) / lengthSquared).clamp(0.0, 1.0);
    final nearestX = ax + dx * t;
    final nearestY = ay + dy * t;
    final distance = math.sqrt(nearestX * nearestX + nearestY * nearestY);
    if (distance < best) {
      best = distance;
    }
  }

  return best;
}

List<GeoPoint> simplifyTraceForRouting(
  List<GeoPoint> points, {
  double minSpacingMeters = 12,
  double toleranceMeters = 10,
  int maxWaypoints = 40,
}) {
  if (points.length <= 2) {
    return List<GeoPoint>.unmodifiable(points);
  }
  if (minSpacingMeters < 0) {
    throw ArgumentError.value(
      minSpacingMeters,
      'minSpacingMeters',
      'Must not be negative.',
    );
  }
  if (toleranceMeters <= 0) {
    throw ArgumentError.value(
      toleranceMeters,
      'toleranceMeters',
      'Must be greater than zero.',
    );
  }
  if (maxWaypoints < 2) {
    throw ArgumentError.value(
      maxWaypoints,
      'maxWaypoints',
      'Must be at least 2.',
    );
  }

  final spaced = <GeoPoint>[points.first];
  for (final point in points.skip(1).take(points.length - 2)) {
    if (haversineMeters(spaced.last, point) >= minSpacingMeters) {
      spaced.add(point);
    }
  }
  if (spaced.length == 1 || haversineMeters(spaced.last, points.last) > 0.5) {
    spaced.add(points.last);
  } else {
    spaced[spaced.length - 1] = points.last;
  }

  if (spaced.length <= 2) {
    return List<GeoPoint>.unmodifiable(spaced);
  }

  var tolerance = toleranceMeters;
  var simplified = _douglasPeucker(spaced, tolerance);
  for (
    var attempt = 0;
    simplified.length > maxWaypoints && attempt < 8;
    attempt++
  ) {
    tolerance *= 1.55;
    simplified = _douglasPeucker(spaced, tolerance);
  }

  if (simplified.length <= maxWaypoints) {
    return List<GeoPoint>.unmodifiable(simplified);
  }

  final capped = <GeoPoint>[simplified.first];
  final stride = (simplified.length - 1) / (maxWaypoints - 1);
  for (var index = 1; index < maxWaypoints - 1; index++) {
    capped.add(simplified[(index * stride).round()]);
  }
  capped.add(simplified.last);
  return List<GeoPoint>.unmodifiable(capped);
}

List<List<GeoPoint>> chunkRouteWaypoints(
  List<GeoPoint> points, {
  int maxPointsPerChunk = 20,
}) {
  if (maxPointsPerChunk < 2) {
    throw ArgumentError.value(
      maxPointsPerChunk,
      'maxPointsPerChunk',
      'Must be at least 2.',
    );
  }
  if (points.length <= maxPointsPerChunk) {
    return [List<GeoPoint>.unmodifiable(points)];
  }

  final chunks = <List<GeoPoint>>[];
  var start = 0;
  while (start < points.length - 1) {
    final end = math.min(start + maxPointsPerChunk - 1, points.length - 1);
    chunks.add(List<GeoPoint>.unmodifiable(points.sublist(start, end + 1)));
    start = end;
  }
  return List<List<GeoPoint>>.unmodifiable(chunks);
}

List<GeoPoint> simplifyPolylineForDisplay(
  List<GeoPoint> points, {
  double toleranceMeters = 1.5,
  int maxPoints = 2200,
}) {
  if (points.length <= 2) {
    return List<GeoPoint>.unmodifiable(points);
  }
  if (toleranceMeters <= 0) {
    throw ArgumentError.value(
      toleranceMeters,
      'toleranceMeters',
      'Must be greater than zero.',
    );
  }
  if (maxPoints < 2) {
    throw ArgumentError.value(maxPoints, 'maxPoints', 'Must be at least 2.');
  }

  var tolerance = toleranceMeters;
  var simplified = _douglasPeucker(points, tolerance);
  for (
    var attempt = 0;
    simplified.length > maxPoints && attempt < 8;
    attempt++
  ) {
    tolerance *= 1.8;
    simplified = _douglasPeucker(points, tolerance);
  }

  if (simplified.length <= maxPoints) {
    return List<GeoPoint>.unmodifiable(simplified);
  }

  final capped = <GeoPoint>[simplified.first];
  final stride = (simplified.length - 1) / (maxPoints - 1);
  for (var index = 1; index < maxPoints - 1; index++) {
    capped.add(simplified[(index * stride).round()]);
  }
  capped.add(simplified.last);
  return List<GeoPoint>.unmodifiable(capped);
}

const _displayEarthRadiusMeters = 6378137.0;

/// Strict-error, planner-only display simplification. Original geometry, user
/// waypoints, recording, routing, navigation and export are not mutated.
/// [maxPoints] is per rendered line (with shared endpoints), not an excuse to
/// loosen tolerance or sample away bends. Complex sections keep original points.
List<List<GeoPoint>> plannerDisplayPolylineChunks(
  List<GeoPoint> points, {
  List<GeoPoint> protectedPoints = const [],
  double toleranceMeters = 1.5,
  int maxPoints = 2200,
}) {
  if (!toleranceMeters.isFinite || toleranceMeters <= 0) {
    throw ArgumentError.value(toleranceMeters, 'toleranceMeters');
  }
  if (maxPoints < 2) {
    throw ArgumentError.value(maxPoints, 'maxPoints', 'Must be at least 2.');
  }
  if (points.length < 2) return const [];
  // In release builds GeoPoint assertions are not enforced. Never send invalid
  // coordinates or invent a partial route across invalid input to the renderer.
  if (points.any(
    (point) =>
        !point.latitude.isFinite ||
        !point.longitude.isFinite ||
        point.latitude.abs() > 90 ||
        point.longitude.abs() > 180,
  )) {
    return const [];
  }
  final protected = {
    for (final point in protectedPoints) (point.latitude, point.longitude),
  };
  final result = <List<GeoPoint>>[];
  var pending = <GeoPoint>[];
  for (final raw in chunkRouteWaypoints(points, maxPointsPerChunk: maxPoints)) {
    final simplified = _strictDisplayChunk(raw, protected, toleranceMeters);
    if (pending.isEmpty) {
      pending.addAll(simplified);
    } else if (pending.length + simplified.length - 1 <= maxPoints) {
      // The raw chunks overlap by exactly one original sample.
      pending.addAll(simplified.skip(1));
    } else {
      result.add(List<GeoPoint>.unmodifiable(pending));
      pending = [...simplified];
    }
  }
  if (pending.isNotEmpty) result.add(List<GeoPoint>.unmodifiable(pending));
  return List<List<GeoPoint>>.unmodifiable(result);
}

List<GeoPoint> _strictDisplayChunk(
  List<GeoPoint> points,
  Set<(double, double)> protected,
  double toleranceMeters,
) {
  if (points.length <= 2) return points;
  var minLongitude = points.first.longitude;
  var maxLongitude = points.first.longitude;
  for (final point in points) {
    minLongitude = math.min(minLongitude, point.longitude);
    maxLongitude = math.max(maxLongitude, point.longitude);
    // Do not assume a wrapped or polar Mercator segment is an ordinary line.
    if (point.latitude.abs() >= 85 || maxLongitude - minLongitude >= 180) {
      return points;
    }
  }

  // MapLibre uses EPSG:3857 Web Mercator. The error bound is in projected
  // metres, not a physical or geodesic distance guarantee.
  final projected = [
    for (final point in points)
      math.Point<double>(
        _displayEarthRadiusMeters * _degreesToRadians(point.longitude),
        _displayEarthRadiusMeters *
            math.log(
              math.tan(math.pi / 4 + _degreesToRadians(point.latitude) / 2),
            ),
      ),
  ];
  final anchors = [
    0,
    for (var index = 1; index < points.length - 1; index++)
      if (protected.contains((points[index].latitude, points[index].longitude)))
        index,
    points.length - 1,
  ];
  final keep = List<bool>.filled(points.length, false);
  for (final anchor in anchors) {
    keep[anchor] = true;
  }
  final stack = <(int, int)>[
    for (var index = 1; index < anchors.length; index++)
      (anchors[index - 1], anchors[index]),
  ];
  final toleranceSquared = toleranceMeters * toleranceMeters;
  // Bound worst-case RDP work. If the budget is exhausted, keep the entire
  // original chunk, never silently weaken accuracy to meet a point limit.
  var remainingProbes = points.length * 64;
  while (stack.isNotEmpty) {
    final (start, end) = stack.removeLast();
    if (end - start <= 1) continue;
    final a = projected[start];
    final b = projected[end];
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final lengthSquared = dx * dx + dy * dy;
    var bestIndex = -1;
    var bestDistanceSquared = toleranceSquared;
    for (var index = start + 1; index < end; index++) {
      if (--remainingProbes < 0) return points;
      final p = projected[index];
      final t = lengthSquared == 0
          ? 0.0
          : (((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared).clamp(
              0.0,
              1.0,
            );
      final x = p.x - (a.x + dx * t);
      final y = p.y - (a.y + dy * t);
      final distanceSquared = x * x + y * y;
      if (distanceSquared > bestDistanceSquared) {
        bestIndex = index;
        bestDistanceSquared = distanceSquared;
      }
    }
    if (bestIndex >= 0) {
      keep[bestIndex] = true;
      stack
        ..add((start, bestIndex))
        ..add((bestIndex, end));
    }
  }
  return [
    for (var index = 0; index < points.length; index++)
      if (keep[index]) points[index],
  ];
}

List<GeoPoint> _douglasPeucker(List<GeoPoint> points, double toleranceMeters) {
  final keep = List<bool>.filled(points.length, false)
    ..first = true
    ..last = true;
  final stack = <(int, int)>[(0, points.length - 1)];

  while (stack.isNotEmpty) {
    final (start, end) = stack.removeLast();
    if (end - start <= 1) {
      continue;
    }

    var bestIndex = -1;
    var bestDistance = 0.0;
    final segment = [points[start], points[end]];
    for (var index = start + 1; index < end; index++) {
      final distance = distanceToPolylineMeters(points[index], segment);
      if (distance > bestDistance) {
        bestDistance = distance;
        bestIndex = index;
      }
    }

    if (bestIndex >= 0 && bestDistance > toleranceMeters) {
      keep[bestIndex] = true;
      stack
        ..add((start, bestIndex))
        ..add((bestIndex, end));
    }
  }

  return [
    for (var index = 0; index < points.length; index++)
      if (keep[index]) points[index],
  ];
}

double _degreesToRadians(double degrees) => degrees * math.pi / 180;
