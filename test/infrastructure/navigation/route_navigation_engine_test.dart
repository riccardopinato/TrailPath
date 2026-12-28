import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/domain/battery_policy.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/services/service_contracts.dart';
import 'package:trail_path/infrastructure/navigation/route_navigation_engine.dart';

void main() {
  test('stop during initial reset never creates a GPS stream', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);

    const route = RoutePlan(
      geometry: [
        GeoPoint(latitude: 45.0, longitude: 11.0),
        GeoPoint(latitude: 45.0, longitude: 11.01),
      ],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );

    final starting = engine.start(route);
    await engine.stop();
    await starting;

    expect(location.watchCalls, 0);
  });

  test('closed GPS stream stops navigation and allows a new session', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    final events = <NavigationEvent>[];
    final errors = <Object>[];
    final sub = engine.events.listen(events.add, onError: errors.add);
    addTearDown(() async {
      await sub.cancel();
      await engine.dispose();
      await location.finish();
    });
    const route = RoutePlan(
      geometry: [
        GeoPoint(latitude: 45, longitude: 11),
        GeoPoint(latitude: 45, longitude: 11.01),
      ],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );

    await engine.start(route);
    await _fix(location, route.geometry.first);
    await location.finish();
    await Future<void>.delayed(Duration.zero);
    expect(events.last.type, NavigationEventType.stopped);
    expect(errors.single, isA<StateError>());
    await engine.setBatteryMode(BatteryMode.saver);
    expect(location.watchCalls, 1);

    // Reopen with a real replacement stream, then intentionally stop. The
    // cancellation must not be reported as another unexpected interruption.
    location.replaceStream();
    await engine.start(route);
    await _fix(location, route.geometry.first);
    expect(events.last.type, NavigationEventType.instruction);
    await engine.stop();
    await location.finish();
    await Future<void>.delayed(Duration.zero);
    expect(errors, hasLength(1));
  });

  test('GPS completion after a battery mode change is reported', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    final events = <NavigationEvent>[];
    final errors = <Object>[];
    final sub = engine.events.listen(events.add, onError: errors.add);
    addTearDown(() async {
      await sub.cancel();
      await engine.dispose();
      await location.finish();
    });
    const route = RoutePlan(
      geometry: [
        GeoPoint(latitude: 45, longitude: 11),
        GeoPoint(latitude: 45, longitude: 11.01),
      ],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );

    await engine.start(route);
    await engine.setBatteryMode(BatteryMode.saver);
    expect(location.watchModes.last, BatteryMode.saver);
    expect(errors, isEmpty);
    await location.finish();
    await Future<void>.delayed(Duration.zero);
    expect(events.last.type, NavigationEventType.stopped);
    expect(errors.single, isA<StateError>());
  });

  test('navigation emits off-route and back-on-route transitions', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(
      locationEngine: location,
      offRouteThresholdMeters: 40,
      backOnRouteThresholdMeters: 20,
    );
    addTearDown(engine.dispose);

    const route = RoutePlan(
      geometry: [
        GeoPoint(latitude: 45.0, longitude: 11.0),
        GeoPoint(latitude: 45.0, longitude: 11.01),
      ],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );

    final events = <NavigationEvent>[];
    final sub = engine.events.listen(events.add);
    addTearDown(sub.cancel);

    await engine.start(route);

    expect(location.lastKeepAliveInBackground, isTrue);

    location.add(
      const PositionSample(
        point: GeoPoint(latitude: 45.001, longitude: 11.005),
        accuracyMeters: 5,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(events.any((e) => e.type == NavigationEventType.offRoute), isTrue);

    location.add(
      const PositionSample(
        point: GeoPoint(latitude: 45.00005, longitude: 11.005),
        accuracyMeters: 5,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(
      events.any((e) => e.type == NavigationEventType.backOnRoute),
      isTrue,
    );
  });

  test('navigation emits arrival near route endpoint', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);

    const route = RoutePlan(
      geometry: [
        GeoPoint(latitude: 45.0, longitude: 11.0),
        GeoPoint(latitude: 45.0, longitude: 11.01),
      ],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );

    final events = <NavigationEvent>[];
    final sub = engine.events.listen(events.add);
    addTearDown(sub.cancel);

    await engine.start(route);

    location.add(
      const PositionSample(
        point: GeoPoint(latitude: 45.0, longitude: 11.00995),
        accuracyMeters: 5,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(events.any((e) => e.type == NavigationEventType.arrived), isTrue);
  });
  test('closed loop cannot arrive from jitter at its starting point', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);
    const start = GeoPoint(latitude: 45, longitude: 11);
    const east = GeoPoint(latitude: 45, longitude: 11.002);
    const northEast = GeoPoint(latitude: 45.002, longitude: 11.002);
    const north = GeoPoint(latitude: 45.002, longitude: 11);
    const route = RoutePlan(
      geometry: [start, east, northEast, north, start],
      distanceMeters: 760,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );
    final events = <NavigationEvent>[];
    final sub = engine.events.listen(events.add);
    addTearDown(sub.cancel);
    await engine.start(route);

    // This point is exactly on the final leg, not the first leg. A closest-
    // segment-only projection used to report nearly-complete progress.
    await _fix(location, const GeoPoint(latitude: 45.00008, longitude: 11));
    expect(events.last.type, isNot(NavigationEventType.arrived));
    expect(events.last.progressMeters, lessThan(30));
    await _fix(location, start);
    expect(events.where((e) => e.type == NavigationEventType.arrived), isEmpty);

    for (final point in [east, northEast, north, start]) {
      await _fix(location, point);
    }
    expect(events.last.type, NavigationEventType.arrived);
    expect(events.last.remainingMeters, lessThan(5));
    await _fix(location, start);
    expect(
      events.where((e) => e.type == NavigationEventType.arrived),
      hasLength(1),
    );

    // Reusing the engine must not carry a previous route's completion state.
    await engine.start(route);
    await _fix(location, start);
    expect(events.last.type, isNot(NavigationEventType.arrived));
    expect(events.last.progressMeters, lessThan(30));
  });

  test(
    'out-and-back follows the return leg through overlapping geometry',
    () async {
      final location = _FakeLocationEngine();
      final engine = RouteNavigationEngine(locationEngine: location);
      addTearDown(engine.dispose);
      const start = GeoPoint(latitude: 45, longitude: 11);
      const middle = GeoPoint(latitude: 45, longitude: 11.001);
      const turn = GeoPoint(latitude: 45, longitude: 11.002);
      const route = RoutePlan(
        geometry: [start, turn, start],
        distanceMeters: 314,
        ascentMeters: 0,
        descentMeters: 0,
        estimatedDuration: Duration(minutes: 10),
        profile: RouteProfile.hiking,
      );
      final events = <NavigationEvent>[];
      final sub = engine.events.listen(events.add);
      addTearDown(sub.cancel);
      await engine.start(route);

      await _fix(location, start);
      await _fix(location, middle);
      final outbound = events.last.progressMeters;
      expect(outbound, lessThan(100));
      await _fix(location, middle);
      expect(events.last.progressMeters, closeTo(outbound, 1));
      expect(
        events.where((e) => e.type == NavigationEventType.arrived),
        isEmpty,
      );

      await _fix(location, turn);
      await engine.setBatteryMode(BatteryMode.saver);
      await _fix(location, middle);
      expect(events.last.progressMeters, greaterThan(200));
      expect(events.last.type, isNot(NavigationEventType.arrived));
      await _fix(location, start);
      expect(events.last.type, NavigationEventType.arrived);
    },
  );

  test('stationary uncertainty cannot complete a tiny closed route', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);
    const start = GeoPoint(latitude: 45, longitude: 11);
    const east = GeoPoint(latitude: 45, longitude: 11.00005);
    const northEast = GeoPoint(latitude: 45.000035, longitude: 11.00005);
    const north = GeoPoint(latitude: 45.000035, longitude: 11);
    const route = RoutePlan(
      geometry: [start, east, northEast, north, start],
      distanceMeters: 15.646,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 1),
      profile: RouteProfile.hiking,
    );
    final events = <NavigationEvent>[];
    final sub = engine.events.listen(events.add);
    addTearDown(sub.cancel);
    await engine.start(route);

    // Every fix lies within the first fix's combined accuracy radius.
    // Repeated stationary jitter must not accumulate route progress.
    for (final point in [start, east, start, east, northEast, north, start]) {
      await _fix(location, point);
      expect(events.last.progressMeters, closeTo(0, 0.1));
    }
    expect(events.where((e) => e.type == NavigationEventType.arrived), isEmpty);

    // A finish within the uncertainty of the start is not an open endpoint
    // simply because the coordinates are slightly different.
    const nearStart = GeoPoint(latitude: 45, longitude: 11.00001);
    const almostClosed = RoutePlan(
      geometry: [start, east, northEast, north, nearStart],
      distanceMeters: 15.725,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 1),
      profile: RouteProfile.hiking,
    );
    await engine.start(almostClosed);
    for (final point in [start, east, start, northEast, north, nearStart]) {
      await _fix(location, point);
      expect(events.last.progressMeters, closeTo(0, 0.1));
    }
    expect(events.where((e) => e.type == NavigationEventType.arrived), isEmpty);
  });

  test('sub-threshold fixes preserve the anchor until real movement', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);
    const start = GeoPoint(latitude: 45, longitude: 11);
    const turn = GeoPoint(latitude: 45, longitude: 11.002);
    const route = RoutePlan(
      geometry: [start, turn, start],
      distanceMeters: 314,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );
    final events = <NavigationEvent>[];
    final sub = engine.events.listen(events.add);
    addTearDown(sub.cancel);
    await engine.start(route);

    await _fix(location, start);
    await _fix(location, const GeoPoint(latitude: 45, longitude: 11.00005));
    await _fix(location, const GeoPoint(latitude: 45, longitude: 11.00010));
    expect(events.last.progressMeters, closeTo(0, 0.1));
    await _fix(location, const GeoPoint(latitude: 45, longitude: 11.00015));
    expect(events.last.progressMeters, greaterThan(10));
    expect(events.where((e) => e.type == NavigationEventType.arrived), isEmpty);
  });

  test('a sparse GPS gap re-anchors on an unambiguous route section', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);
    const start = GeoPoint(latitude: 45, longitude: 11);
    const rejoin = GeoPoint(latitude: 45.002, longitude: 11);
    const end = GeoPoint(latitude: 45.003, longitude: 11);
    const route = RoutePlan(
      geometry: [
        start,
        GeoPoint(latitude: 45, longitude: 11.02),
        GeoPoint(latitude: 45.002, longitude: 11.02),
        rejoin,
        end,
      ],
      distanceMeters: 3479,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 30),
      profile: RouteProfile.hiking,
    );
    final events = <NavigationEvent>[];
    final sub = engine.events.listen(events.add);
    addTearDown(sub.cancel);
    await engine.start(route);

    await _fix(location, start);
    // The chord is short even though route distance is long. A unique fix
    // can re-anchor navigation after a gap without claiming traversal.
    await _fix(location, rejoin);
    expect(events.last.progressMeters, greaterThan(3300));
    expect(events.last.type, isNot(NavigationEventType.arrived));
    await _fix(location, end);
    expect(events.last.type, NavigationEventType.arrived);
  });

  test('poor accuracy cannot confirm arrival until a reliable fix', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);
    const end = GeoPoint(latitude: 45, longitude: 11.01);
    const route = RoutePlan(
      geometry: [GeoPoint(latitude: 45, longitude: 11), end],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );
    final events = <NavigationEvent>[];
    final sub = engine.events.listen(events.add);
    addTearDown(sub.cancel);
    await engine.start(route);

    await _fix(location, end, accuracy: 35);
    expect(events.where((e) => e.type == NavigationEventType.arrived), isEmpty);
    await _fix(location, end);
    expect(events.last.type, NavigationEventType.arrived);
  });

  test('off-route detour can rejoin an unambiguous section', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);
    const start = GeoPoint(latitude: 45, longitude: 11);
    const end = GeoPoint(latitude: 45, longitude: 11.01);
    const route = RoutePlan(
      geometry: [start, end],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );
    final events = <NavigationEvent>[];
    final sub = engine.events.listen(events.add);
    addTearDown(sub.cancel);
    await engine.start(route);

    await _fix(location, start);
    await _fix(location, const GeoPoint(latitude: 45.001, longitude: 11.008));
    expect(events.last.type, NavigationEventType.offRoute);
    await _fix(location, const GeoPoint(latitude: 45, longitude: 11.008));
    expect(events.last.type, NavigationEventType.backOnRoute);
    expect(events.last.progressMeters, greaterThan(600));
    await _fix(location, end);
    expect(events.last.type, NavigationEventType.arrived);
  });

  test('rapid battery-mode changes keep the latest GPS mode', () async {
    final location = _FakeLocationEngine();
    final engine = RouteNavigationEngine(locationEngine: location);
    addTearDown(engine.dispose);

    const route = RoutePlan(
      geometry: [
        GeoPoint(latitude: 45.0, longitude: 11.0),
        GeoPoint(latitude: 45.0, longitude: 11.01),
      ],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );

    await engine.start(route, mode: BatteryMode.balanced);

    final first = engine.setBatteryMode(BatteryMode.performance);
    final second = engine.setBatteryMode(BatteryMode.saver);
    await Future.wait([first, second]);

    expect(location.watchModes.last, BatteryMode.saver);
  });

  test('dispose during pending start never creates a GPS stream', () async {
    final location = _FakeLocationEngine()
      ..serviceEnabledCompleter = Completer<bool>();
    final engine = RouteNavigationEngine(locationEngine: location);

    const route = RoutePlan(
      geometry: [
        GeoPoint(latitude: 45.0, longitude: 11.0),
        GeoPoint(latitude: 45.0, longitude: 11.01),
      ],
      distanceMeters: 786,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: Duration(minutes: 10),
      profile: RouteProfile.hiking,
    );

    final startFuture = engine.start(route);
    await Future<void>.delayed(Duration.zero);
    await engine.dispose();

    location.serviceEnabledCompleter!.complete(true);
    await startFuture;

    expect(location.watchCalls, 0);
  });
}

Future<void> _fix(
  _FakeLocationEngine location,
  GeoPoint point, {
  double accuracy = 5,
}) async {
  location.add(PositionSample(point: point, accuracyMeters: accuracy));
  await Future<void>.delayed(Duration.zero);
}

class _FakeLocationEngine implements LocationEngine {
  var _controller = StreamController<PositionSample>.broadcast();

  Future<void> finish() async {
    await _controller.close();
  }

  void replaceStream() {
    _controller = StreamController<PositionSample>.broadcast();
  }

  bool lastKeepAliveInBackground = false;
  int watchCalls = 0;
  final List<BatteryMode> watchModes = [];
  Completer<bool>? serviceEnabledCompleter;

  void add(PositionSample sample) => _controller.add(sample);

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> isServiceEnabled() =>
      serviceEnabledCompleter?.future ?? Future<bool>.value(true);

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<PositionSample?> current() async => null;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;

  @override
  Stream<PositionSample> watch({
    BatteryMode mode = BatteryMode.balanced,
    bool keepAliveInBackground = false,
  }) {
    watchCalls++;
    watchModes.add(mode);
    lastKeepAliveInBackground = keepAliveInBackground;
    return _controller.stream;
  }
}
