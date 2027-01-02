import 'package:trail_path/core/domain/geo_math.dart';
import 'package:trail_path/core/domain/models.dart';

ElevationProfile buildElevationProfile(
  List<GeoPoint> elevatedPoints, {
  required String source,
  double noiseThresholdMeters = 2,
}) {
  if (elevatedPoints.length < 2 ||
      elevatedPoints.any((point) => point.elevationMeters == null)) {
    return const ElevationProfile.unavailable();
  }

  final samples = <ElevationSample>[];
  var cumulativeDistance = 0.0;
  var ascent = 0.0;
  var descent = 0.0;
  var minElevation = elevatedPoints.first.elevationMeters!;
  var maxElevation = elevatedPoints.first.elevationMeters!;

  samples.add(
    ElevationSample(
      point: elevatedPoints.first,
      distanceMeters: 0,
      gradePercent: 0,
    ),
  );

  for (var index = 1; index < elevatedPoints.length; index++) {
    final previous = elevatedPoints[index - 1];
    final current = elevatedPoints[index];
    final segmentDistance = haversineMeters(previous, current);
    cumulativeDistance += segmentDistance;

    final previousElevation = previous.elevationMeters!;
    final currentElevation = current.elevationMeters!;
    final delta = currentElevation - previousElevation;

    if (delta.abs() >= noiseThresholdMeters) {
      if (delta > 0) {
        ascent += delta;
      } else {
        descent += -delta;
      }
    }

    if (currentElevation < minElevation) {
      minElevation = currentElevation;
    }
    if (currentElevation > maxElevation) {
      maxElevation = currentElevation;
    }

    final grade = segmentDistance <= 0
        ? 0.0
        : (delta / segmentDistance * 100).clamp(-60.0, 60.0).toDouble();

    samples.add(
      ElevationSample(
        point: current,
        distanceMeters: cumulativeDistance,
        gradePercent: grade,
      ),
    );
  }

  return ElevationProfile(
    points: List<GeoPoint>.unmodifiable(elevatedPoints),
    samples: List<ElevationSample>.unmodifiable(samples),
    ascentMeters: ascent,
    descentMeters: descent,
    minElevationMeters: minElevation,
    maxElevationMeters: maxElevation,
    isAvailable: true,
    source: source,
  );
}

/// Keep authoritative route geometry intact when persisting or exporting.
///
/// A terrain profile may contain resampled/interpolated positions rather
/// than original route vertices. Preserve all original points, timestamps
/// and supplied elevations; enrich only a uniquely matched original point
/// with one unambiguous finite elevation sample. Never infer elevation for
/// unsampled points or repeated coordinates (e.g. loops/bridges).
List<GeoPoint> routeGeometryWithSampledElevation(
  List<GeoPoint> geometry,
  ElevationProfile profile,
) {
  if (!profile.isAvailable ||
      geometry.every((point) => point.elevationMeters != null)) {
    return List<GeoPoint>.unmodifiable(geometry);
  }

  final elevations = <(double, double), double>{};
  final ambiguous = <(double, double)>{};
  for (final sample in profile.points) {
    final key = (sample.latitude, sample.longitude);
    final altitude = sample.elevationMeters;
    if (!sample.latitude.isFinite ||
        !sample.longitude.isFinite ||
        altitude == null ||
        !altitude.isFinite) {
      // A malformed duplicate cannot establish an unambiguous match.
      ambiguous.add(key);
      continue;
    }
    final previous = elevations[key];
    if (previous != null && previous != altitude) {
      ambiguous.add(key);
    } else {
      elevations[key] = altitude;
    }
  }

  final seen = <(double, double)>{};
  for (final point in geometry) {
    final key = (point.latitude, point.longitude);
    if (elevations.containsKey(key) && !seen.add(key)) {
      ambiguous.add(key);
    }
  }

  return List<GeoPoint>.unmodifiable(
    geometry.map((point) {
      final key = (point.latitude, point.longitude);
      final altitude = elevations[key];
      if (point.elevationMeters != null ||
          altitude == null ||
          ambiguous.contains(key)) {
        return point;
      }
      return point.copyWith(elevationMeters: altitude);
    }),
  );
}

/// Select the nearest measured sample by the chart's cumulative-distance
/// coordinate, not by its index: GPX samples need not be evenly spaced.
int? nearestElevationSampleIndex(ElevationProfile profile, double fraction) {
  final samples = profile.samples;
  if (!profile.isAvailable ||
      samples.length < 2 ||
      !fraction.isFinite ||
      samples.any(
        (sample) =>
            !sample.distanceMeters.isFinite ||
            sample.point.elevationMeters?.isFinite != true,
      )) {
    return null;
  }
  final totalDistance = samples.last.distanceMeters;
  if (totalDistance <= 0) return null;
  final normalized = fraction.clamp(0.0, 1.0).toDouble();
  if (normalized == 0) return 0;
  if (normalized == 1) return samples.length - 1;
  final target = normalized * totalDistance;

  // Lower bound on the ordered cumulative distances produced by
  // buildElevationProfile; the prior sample wins a tie.
  var low = 0;
  var high = samples.length - 1;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    if (samples[mid].distanceMeters < target) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  if (low == 0) return 0;
  final previous = samples[low - 1];
  final next = samples[low];
  return target - previous.distanceMeters <= next.distanceMeters - target
      ? low - 1
      : low;
}
