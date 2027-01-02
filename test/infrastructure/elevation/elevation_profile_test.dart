import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trail_path/core/domain/elevation_math.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/infrastructure/elevation/open_meteo_elevation_engine.dart';

void main() {
  test('elevation profile calculates ascent descent and grade', () {
    final profile = buildElevationProfile(
      const [
        GeoPoint(latitude: 45.0, longitude: 11.0, elevationMeters: 100),
        GeoPoint(latitude: 45.005, longitude: 11.005, elevationMeters: 130),
        GeoPoint(latitude: 45.01, longitude: 11.01, elevationMeters: 120),
      ],
      source: 'test',
      noiseThresholdMeters: 0,
    );

    expect(profile.isAvailable, isTrue);
    expect(profile.ascentMeters, 30);
    expect(profile.descentMeters, 10);
    expect(profile.minElevationMeters, 100);
    expect(profile.maxElevationMeters, 130);
    expect(profile.samples, hasLength(3));
    expect(profile.samples[1].gradePercent, greaterThan(0));
    expect(profile.samples[2].gradePercent, lessThan(0));
  });

  test('persistence enriches only exact unique finite altitude matches', () {
    final time = DateTime.utc(2026, 12, 1, 10);
    final geometry = [
      GeoPoint(
        latitude: 45,
        longitude: 11,
        elevationMeters: 80,
        timestamp: time,
      ),
      GeoPoint(latitude: 45.01, longitude: 11, timestamp: time),
      GeoPoint(latitude: 45.02, longitude: 11, timestamp: time),
      GeoPoint(latitude: 45.03, longitude: 11, timestamp: time),
      GeoPoint(
        latitude: 45.03,
        longitude: 11,
        timestamp: time.add(const Duration(seconds: 1)),
      ),
      GeoPoint(latitude: 45.04, longitude: 11, timestamp: time),
      GeoPoint(latitude: 45.05, longitude: 11, timestamp: time),
    ];
    const profile = ElevationProfile(
      points: [
        GeoPoint(latitude: 45, longitude: 11, elevationMeters: 900),
        GeoPoint(latitude: 45.01, longitude: 11, elevationMeters: -12),
        GeoPoint(latitude: 45.0100001, longitude: 11, elevationMeters: 125),
        GeoPoint(latitude: 45.0200001, longitude: 11, elevationMeters: 150),
        GeoPoint(latitude: 45.03, longitude: 11, elevationMeters: 200),
        GeoPoint(latitude: 45.04, longitude: 11, elevationMeters: 250),
        GeoPoint(latitude: 45.04, longitude: 11, elevationMeters: 251),
        GeoPoint(latitude: 45.05, longitude: 11, elevationMeters: 300),
        GeoPoint(latitude: 45.05, longitude: 11, elevationMeters: double.nan),
      ],
      samples: [],
      ascentMeters: 0,
      descentMeters: 0,
      minElevationMeters: 0,
      maxElevationMeters: 0,
    );
    final persisted = routeGeometryWithSampledElevation(geometry, profile);
    expect(persisted, hasLength(geometry.length));
    expect(persisted.map((point) => point.elevationMeters), [
      80,
      -12,
      null,
      null,
      null,
      null,
      null,
    ]);
    for (var index = 0; index < geometry.length; index++) {
      expect(persisted[index].latitude, geometry[index].latitude);
      expect(persisted[index].longitude, geometry[index].longitude);
      expect(persisted[index].timestamp, geometry[index].timestamp);
    }
    expect(geometry[1].elevationMeters, isNull);
    expect(() => persisted.clear(), throwsUnsupportedError);
  });

  test('unavailable terrain keeps every original point unchanged', () {
    const geometry = [
      GeoPoint(latitude: 45, longitude: 11, elevationMeters: 0),
      GeoPoint(latitude: 45.01, longitude: 11),
    ];
    expect(
      routeGeometryWithSampledElevation(
        geometry,
        const ElevationProfile.unavailable(),
      ),
      orderedEquals(geometry),
    );
  });

  test('chart selection uses real cumulative distance for uneven samples', () {
    final profile = buildElevationProfile(const [
      GeoPoint(latitude: 45, longitude: 11, elevationMeters: 100),
      GeoPoint(latitude: 45.001, longitude: 11, elevationMeters: 140),
      GeoPoint(latitude: 45.01, longitude: 11, elevationMeters: 120),
    ], source: 'synthetic GPX');

    expect(nearestElevationSampleIndex(profile, 0.1), 1);
    expect(nearestElevationSampleIndex(profile, 0.9), 2);
    expect(nearestElevationSampleIndex(profile, -0.5), 0);
    expect(nearestElevationSampleIndex(profile, 1.5), 2);
    expect(nearestElevationSampleIndex(profile, double.nan), isNull);
    expect(
      nearestElevationSampleIndex(const ElevationProfile.unavailable(), 0.5),
      isNull,
    );
    final coincident = buildElevationProfile(const [
      GeoPoint(latitude: 45, longitude: 11, elevationMeters: 100),
      GeoPoint(latitude: 45, longitude: 11, elevationMeters: 101),
    ], source: 'synthetic');
    expect(nearestElevationSampleIndex(coincident, 0.5), isNull);
  });

  test('elevation noise threshold filters tiny DEM oscillations', () {
    final profile = buildElevationProfile(
      const [
        GeoPoint(latitude: 45.0, longitude: 11.0, elevationMeters: 100),
        GeoPoint(latitude: 45.001, longitude: 11.001, elevationMeters: 101),
        GeoPoint(latitude: 45.002, longitude: 11.002, elevationMeters: 100),
      ],
      source: 'test',
      noiseThresholdMeters: 2,
    );

    expect(profile.ascentMeters, 0);
    expect(profile.descentMeters, 0);
  });

  test('route resampling respects the 100 point elevation API limit', () {
    final points = List<GeoPoint>.generate(
      250,
      (index) => GeoPoint(
        latitude: 45 + index * 0.0001,
        longitude: 11 + index * 0.0001,
      ),
    );

    final sampled = resampleRouteByDistance(points, maxPoints: 100);

    expect(sampled, hasLength(100));
    expect(sampled.first.latitude, points.first.latitude);
    expect(sampled.last.latitude, closeTo(points.last.latitude, 0.000001));
  });

  test('route resampling follows the short arc across the dateline', () {
    const points = [
      GeoPoint(latitude: 0, longitude: 179),
      GeoPoint(latitude: 0, longitude: -179),
      GeoPoint(latitude: 0, longitude: -178.99),
      GeoPoint(latitude: 0, longitude: -178.98),
    ];

    for (final route in [points, points.reversed.toList()]) {
      final sampled = resampleRouteByDistance(route, maxPoints: 3);
      expect(sampled, hasLength(3));
      expect(sampled.first.longitude, route.first.longitude);
      expect(sampled.last.longitude, route.last.longitude);
      expect(sampled[1].longitude.abs(), greaterThan(179));
      expect(sampled[1].longitude.abs(), lessThanOrEqualTo(180));
    }
  });

  test('elevation request samples the dateline, not Greenwich', () async {
    final engine = OpenMeteoElevationEngine(
      maxSamples: 3,
      client: MockClient((request) async {
        final longitudes = request.url.queryParameters['longitude']!
            .split(',')
            .map(double.parse)
            .toList();
        expect(longitudes, hasLength(3));
        expect(longitudes.first, 179);
        expect(longitudes[1].abs(), greaterThan(179));
        expect(longitudes[1].abs(), lessThanOrEqualTo(180));
        expect(longitudes.last, -178.98);
        return http.Response(
          jsonEncode({
            'elevation': [100.0, 110.0, 120.0],
          }),
          200,
        );
      }),
    );
    addTearDown(engine.dispose);

    final profile = await engine.resolve(const [
      GeoPoint(latitude: 0, longitude: 179),
      GeoPoint(latitude: 0, longitude: -179),
      GeoPoint(latitude: 0, longitude: -178.99),
      GeoPoint(latitude: 0, longitude: -178.98),
    ]);

    expect(profile.isAvailable, isTrue);
    expect(profile.samples, hasLength(3));
    expect(profile.samples.last.distanceMeters, lessThan(230000));
  });

  test(
    'elevation engine retries transient failures and returns a profile',
    () async {
      var requests = 0;
      final engine = OpenMeteoElevationEngine(
        client: MockClient((request) async {
          requests++;
          if (requests == 1) {
            return http.Response('busy', 503);
          }
          return http.Response(
            jsonEncode({
              'elevation': [100.0, 125.0],
            }),
            200,
          );
        }),
        maxRetries: 1,
        retryBaseDelay: Duration.zero,
        delay: (_) async {},
      );
      addTearDown(engine.dispose);

      final profile = await engine.resolve(const [
        GeoPoint(latitude: 45.0, longitude: 11.0),
        GeoPoint(latitude: 45.01, longitude: 11.01),
      ]);

      expect(requests, 2);
      expect(profile.isAvailable, isTrue);
      expect(profile.samples, hasLength(2));
      expect(profile.samples.last.point.elevationMeters, 125);
    },
  );

  test('elevation engine does not retry permanent HTTP failures', () async {
    var requests = 0;
    final engine = OpenMeteoElevationEngine(
      client: MockClient((request) async {
        requests++;
        return http.Response('bad request', 400);
      }),
      maxRetries: 2,
      delay: (_) async {},
    );
    addTearDown(engine.dispose);

    await expectLater(
      engine.resolve(const [
        GeoPoint(latitude: 45.0, longitude: 11.0),
        GeoPoint(latitude: 45.01, longitude: 11.01),
      ]),
      throwsA(isA<ElevationException>()),
    );
    expect(requests, 1);
  });
}
