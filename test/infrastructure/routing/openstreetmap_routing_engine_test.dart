import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/infrastructure/routing/openstreetmap_routing_engine.dart';

void main() {
  test(
    'rejects malformed geometry instead of bridging the missing segment',
    () async {
      final payload = jsonDecode(jsonEncode(_successPayload())) as Map;
      final route = (payload['routes'] as List).single as Map;
      (route['geometry'] as Map)['coordinates'] = [
        [11.0, 45.0],
        [null, 45.005],
        [11.01, 45.01],
      ];
      final engine = OpenStreetMapRoutingEngine(
        client: MockClient(
          (_) async => http.Response(jsonEncode(payload), 200),
        ),
      );
      addTearDown(engine.dispose);
      await expectLater(
        engine.calculate(_request()),
        throwsA(isA<RoutingException>()),
      );
    },
  );

  for (final field in ['distance', 'duration']) {
    for (final value in <Object?>[null, -1, '10', true, 0]) {
      test(
        'rejects invalid provider $field value $value for moving route',
        () async {
          final payload = jsonDecode(jsonEncode(_successPayload())) as Map;
          final route = (payload['routes'] as List).single as Map;
          route[field] = value;
          var requests = 0;
          final engine = OpenStreetMapRoutingEngine(
            client: MockClient((_) async {
              requests++;
              return http.Response(jsonEncode(payload), 200);
            }),
            delay: (_) async {},
          );
          addTearDown(engine.dispose);
          await expectLater(
            engine.calculate(_request()),
            throwsA(isA<RoutingException>()),
          );
          expect(requests, 1);
        },
      );
    }
    test('rejects absent $field instead of inventing zero', () async {
      final payload = jsonDecode(jsonEncode(_successPayload())) as Map;
      final route = (payload['routes'] as List).single as Map;
      route.remove(field);
      final engine = OpenStreetMapRoutingEngine(
        client: MockClient(
          (_) async => http.Response(jsonEncode(payload), 200),
        ),
      );
      addTearDown(engine.dispose);
      await expectLater(
        engine.calculate(_request()),
        throwsA(isA<RoutingException>()),
      );
    });
  }
  test('rejects a duration outside cross-platform integer precision', () async {
    final payload = jsonDecode(jsonEncode(_successPayload())) as Map;
    final route = (payload['routes'] as List).single as Map;
    route['duration'] = 1e15;
    final engine = OpenStreetMapRoutingEngine(
      client: MockClient((_) async => http.Response(jsonEncode(payload), 200)),
    );
    addTearDown(engine.dispose);
    await expectLater(
      engine.calculate(_request()),
      throwsA(isA<RoutingException>()),
    );
  });
  test(
    'retains a legitimate zero provider estimate for a stationary route',
    () async {
      const point = GeoPoint(latitude: 45.0, longitude: 11.0);
      final payload = jsonDecode(jsonEncode(_successPayload())) as Map;
      final route = (payload['routes'] as List).single as Map;
      route['distance'] = 0;
      route['duration'] = 0;
      (route['geometry'] as Map)['coordinates'] = [
        [11.0, 45.0],
        [11.0, 45.0],
      ];
      payload['waypoints'] = [
        {
          'location': [11.0, 45.0],
        },
        {
          'location': [11.0, 45.0],
        },
      ];
      final engine = OpenStreetMapRoutingEngine(
        client: MockClient(
          (_) async => http.Response(jsonEncode(payload), 200),
        ),
      );
      addTearDown(engine.dispose);
      final plan = await engine.calculate(
        const RouteRequest(
          points: [point, point],
          profile: RouteProfile.hiking,
        ),
      );
      expect(plan.isSnapped, isTrue);
      expect(plan.distanceMeters, 0);
      expect(plan.estimatedDuration, Duration.zero);
    },
  );
  for (final duration in [0.4, 900.4, 900.6]) {
    test(
      'preserves fractional distance and nonzero duration estimate $duration',
      () async {
        final payload = jsonDecode(jsonEncode(_successPayload())) as Map;
        final route = (payload['routes'] as List).single as Map;
        route['distance'] = 1250.25;
        route['duration'] = duration;
        final engine = OpenStreetMapRoutingEngine(
          client: MockClient(
            (_) async => http.Response(jsonEncode(payload), 200),
          ),
        );
        addTearDown(engine.dispose);
        final plan = await engine.calculate(_request());
        expect(plan.isSnapped, isTrue);
        expect(plan.distanceMeters, 1250.25);
        expect(
          plan.estimatedDuration.inSeconds,
          duration == 0.4 ? 1 : duration.round(),
        );
      },
    );
  }
  test('rejects malformed metrics in later route chunk', () async {
    final payload =
        jsonDecode(jsonEncode(_nextChunkPayload())) as Map<String, dynamic>;
    final route = (payload['routes'] as List).single as Map;
    route['duration'] = -1;
    final engine = _chunkEngine(payload);
    addTearDown(engine.dispose);
    await expectLater(
      engine.calculate(_chunkRequest()),
      throwsA(isA<RoutingException>()),
    );
  });
  for (final entry in {'distance': 1e308, 'duration': 6e9}.entries) {
    test(
      'rejects nonrepresentable total ${entry.key} across valid chunks',
      () async {
        var calls = 0;
        final engine = OpenStreetMapRoutingEngine(
          client: MockClient((_) async {
            final payload = jsonDecode(
              jsonEncode(
                calls++ == 0 ? _successPayload() : _nextChunkPayload(),
              ),
            ) as Map;
            final route = (payload['routes'] as List).single as Map;
            route[entry.key] = entry.value;
            return http.Response(jsonEncode(payload), 200);
          }),
          maxWaypointsPerRequest: 2,
          maxRetries: 0,
        );
        addTearDown(engine.dispose);
        await expectLater(
          engine.calculate(_chunkRequest()),
          throwsA(
            isA<RoutingException>().having(
              (e) => e.message,
              'message',
              contains('invalid metrics'),
            ),
          ),
        );
        expect(calls, 2);
      },
    );
  }
  for (final field in ['distance', 'duration']) {
    test('rejects nonfinite $field from provider JSON', () async {
      final payload = jsonEncode(_successPayload())
          .replaceFirst(RegExp('"$field":[0-9.]+'), '"$field":1e309');
      final engine = OpenStreetMapRoutingEngine(
        client: MockClient((_) async => http.Response(payload, 200)),
      );
      addTearDown(engine.dispose);
      await expectLater(
        engine.calculate(_request()),
        throwsA(isA<RoutingException>()),
      );
    });
  }

  test(
    'rejects zero metrics with stationary geometry but distinct snaps',
    () async {
      final payload = jsonDecode(jsonEncode(_successPayload())) as Map;
      final route = (payload['routes'] as List).single as Map;
      route['distance'] = 0;
      route['duration'] = 0;
      (route['geometry'] as Map)['coordinates'] = [
        [11.0, 45.0],
        [11.0, 45.0],
      ];
      final engine = OpenStreetMapRoutingEngine(
        client: MockClient(
          (_) async => http.Response(jsonEncode(payload), 200),
        ),
      );
      addTearDown(engine.dispose);
      await expectLater(
        engine.calculate(_request()),
        throwsA(isA<RoutingException>()),
      );
    },
  );

  test('invalid JSON becomes a typed provider failure without retry', () async {
    var requests = 0;
    final engine = OpenStreetMapRoutingEngine(
      client: MockClient((_) async {
        requests++;
        return http.Response('{"code":', 200);
      }),
      delay: (_) async {},
    );
    addTearDown(engine.dispose);
    await expectLater(
      engine.calculate(_request()),
      throwsA(isA<RoutingException>()),
    );
    expect(requests, 1);
  });

  test(
    'retries transient server errors and then returns snapped route',
    () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        if (requests == 1) {
          return http.Response('busy', 503);
        }
        return http.Response(
          jsonEncode(_successPayload()),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final engine = OpenStreetMapRoutingEngine(
        client: client,
        maxRetries: 2,
        retryBaseDelay: Duration.zero,
        delay: (_) async {},
      );
      addTearDown(engine.dispose);

      final plan = await engine.calculate(_request());

      expect(requests, 2);
      expect(plan.isSnapped, isTrue);
      expect(plan.geometry, hasLength(3));
      expect(plan.snappedWaypoints, hasLength(2));
      expect(plan.distanceMeters, 1250);
    },
  );

  test(
    'honors numeric Retry-After for rate limiting before retrying',
    () async {
      var requests = 0;
      final delays = <Duration>[];
      final client = MockClient((request) async {
        requests++;
        if (requests == 1) {
          return http.Response(
            'rate limited',
            429,
            headers: {'retry-after': '2'},
          );
        }
        return http.Response(jsonEncode(_successPayload()), 200);
      });
      final engine = OpenStreetMapRoutingEngine(
        client: client,
        maxRetries: 1,
        maxRetryDelay: const Duration(seconds: 4),
        delay: (duration) async => delays.add(duration),
      );
      addTearDown(engine.dispose);

      await engine.calculate(_request());

      expect(requests, 2);
      expect(delays, [const Duration(seconds: 2)]);
    },
  );

  test('honors HTTP-date Retry-After before retrying', () async {
    var requests = 0;
    final delays = <Duration>[];
    final client = MockClient((request) async {
      requests++;
      if (requests == 1) {
        return http.Response(
          'rate limited',
          429,
          headers: {'retry-after': 'Thu, 24 Sep 2026 14:00:00 GMT'},
        );
      }
      return http.Response(jsonEncode(_successPayload()), 200);
    });
    final engine = OpenStreetMapRoutingEngine(
      client: client,
      maxRetries: 1,
      maxRetryDelay: const Duration(seconds: 4),
      delay: (duration) async => delays.add(duration),
      clock: () => DateTime.utc(2026, 9, 24, 13, 59, 58),
    );
    addTearDown(engine.dispose);

    await engine.calculate(_request());

    expect(requests, 2);
    expect(delays, [const Duration(seconds: 2)]);
  });

  test('does not retry non-transient HTTP failures', () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response('bad request', 400);
    });
    final engine = OpenStreetMapRoutingEngine(
      client: client,
      maxRetries: 3,
      delay: (_) async {},
    );
    addTearDown(engine.dispose);

    await expectLater(
      engine.calculate(_request()),
      throwsA(
        isA<RoutingException>().having(
          (error) => error.message,
          'message',
          contains('HTTP 400'),
        ),
      ),
    );
    expect(requests, 1);
  });

  test('rejects incomplete provider waypoint snapping', () async {
    final payload = _successPayload()
      ..['waypoints'] = [
        {
          'location': [11.0, 45.0],
        },
      ];
    final engine = OpenStreetMapRoutingEngine(
      client: MockClient(
        (request) async => http.Response(jsonEncode(payload), 200),
      ),
      maxRetries: 0,
    );
    addTearDown(engine.dispose);

    await expectLater(
      engine.calculate(_request()),
      throwsA(
        isA<RoutingException>().having(
          (error) => error.message,
          'message',
          contains('Waypoint snapping is incomplete'),
        ),
      ),
    );
  });

  test('joins valid overlapping chunks without fake geometry', () async {
    final engine = _chunkEngine(_nextChunkPayload());
    addTearDown(engine.dispose);
    final plan = await engine.calculate(_chunkRequest());

    expect(plan.isSnapped, isTrue);
    expect(plan.geometry.map((point) => point.longitude), [
      11.0,
      11.005,
      11.01,
      11.015,
      11.02,
    ]);
    expect(plan.snappedWaypoints, hasLength(3));
    expect(plan.distanceMeters, 2500);
    expect(plan.estimatedDuration, const Duration(seconds: 1800));
  });

  test('rejects disconnected geometry even with a shared snap', () async {
    final engine = _chunkEngine(
      _nextChunkPayload(geometryStart: const [11.012, 45.012]),
    );
    addTearDown(engine.dispose);
    await expectLater(
      engine.calculate(_chunkRequest()),
      throwsA(
        isA<RoutingException>().having(
          (error) => error.message,
          'message',
          contains('disconnected geometry'),
        ),
      ),
    );
  });

  test('rejects a conflicting snap at otherwise continuous seam', () async {
    final engine = _chunkEngine(
      _nextChunkPayload(snappedStart: const [11.012, 45.012]),
    );
    addTearDown(engine.dispose);
    await expectLater(
      engine.calculate(_chunkRequest()),
      throwsA(isA<RoutingException>()),
    );
  });
}

RouteRequest _request() {
  return const RouteRequest(
    points: [
      GeoPoint(latitude: 45.0, longitude: 11.0),
      GeoPoint(latitude: 45.01, longitude: 11.01),
    ],
    profile: RouteProfile.hiking,
  );
}

Map<String, dynamic> _successPayload() {
  return {
    'code': 'Ok',
    'routes': [
      {
        'distance': 1250.0,
        'duration': 900.0,
        'geometry': {
          'coordinates': [
            [11.0, 45.0],
            [11.005, 45.005],
            [11.01, 45.01],
          ],
        },
      },
    ],
    'waypoints': [
      {
        'location': [11.0, 45.0],
      },
      {
        'location': [11.01, 45.01],
      },
    ],
  };
}

RouteRequest _chunkRequest() => const RouteRequest(
  points: [
    GeoPoint(latitude: 45.0, longitude: 11.0),
    GeoPoint(latitude: 45.01, longitude: 11.01),
    GeoPoint(latitude: 45.02, longitude: 11.02),
  ],
  profile: RouteProfile.hiking,
);

OpenStreetMapRoutingEngine _chunkEngine(Map<String, dynamic> secondPayload) {
  var requests = 0;
  return OpenStreetMapRoutingEngine(
    client: MockClient((_) async {
      final payload = requests++ == 0 ? _successPayload() : secondPayload;
      return http.Response(jsonEncode(payload), 200);
    }),
    maxWaypointsPerRequest: 2,
    maxRetries: 0,
  );
}

Map<String, dynamic> _nextChunkPayload({
  List<double> geometryStart = const [11.01, 45.01],
  List<double> snappedStart = const [11.01, 45.01],
}) {
  return {
    'code': 'Ok',
    'routes': [
      {
        'distance': 1250.0,
        'duration': 900.0,
        'geometry': {
          'coordinates': [
            geometryStart,
            [11.015, 45.015],
            [11.02, 45.02],
          ],
        },
      },
    ],
    'waypoints': [
      {'location': snappedStart},
      {
        'location': [11.02, 45.02],
      },
    ],
  };
}
