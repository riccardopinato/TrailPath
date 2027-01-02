import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/domain/elevation_math.dart';
import 'package:trail_path/core/domain/geo_math.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/services/service_contracts.dart';
import 'package:trail_path/core/services/service_providers.dart';
import 'package:trail_path/features/planner/application/route_planner_controller.dart';
import 'package:trail_path/infrastructure/elevation/open_meteo_elevation_engine.dart';
import 'package:trail_path/infrastructure/routing/openstreetmap_routing_engine.dart';

void main() {
  ProviderContainer containerWith(
    RoutingEngine engine, {
    ElevationEngine elevationEngine = const UnavailableElevationEngine(),
  }) {
    return ProviderContainer(
      overrides: [
        routingEngineProvider.overrideWithValue(engine),
        elevationEngineProvider.overrideWithValue(elevationEngine),
      ],
    );
  }

  test('route planner calculates distance and supports undo/redo', () async {
    final container = containerWith(const StraightLineRoutingEngine());
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);

    controller.addPoint(const GeoPoint(latitude: 45.0, longitude: 11.0));
    controller.addPoint(const GeoPoint(latitude: 45.0, longitude: 11.01));
    await Future<void>.delayed(Duration.zero);

    var state = container.read(routePlannerProvider);
    expect(state.points, hasLength(2));
    expect(state.geometry, hasLength(2));
    expect(state.distanceMeters, greaterThan(700));
    expect(state.distanceMeters, lessThan(900));
    expect(state.canUndo, isTrue);
    expect(state.canRedo, isFalse);
    expect(state.estimatedDuration, isNot(Duration.zero));
    expect(state.isRouting, isFalse);
    expect(state.isSnapped, isFalse);

    controller.undo();
    await Future<void>.delayed(Duration.zero);
    state = container.read(routePlannerProvider);
    expect(state.points, hasLength(1));
    expect(state.canRedo, isTrue);

    controller.redo();
    await Future<void>.delayed(Duration.zero);
    state = container.read(routePlannerProvider);
    expect(state.points, hasLength(2));
  });

  test('save receipt cannot retire a newer edit or pending routing', () async {
    final container = containerWith(const StraightLineRoutingEngine());
    addTearDown(container.dispose);
    final controller = container.read(routePlannerProvider.notifier);
    const a = GeoPoint(latitude: 45.0, longitude: 11.0);
    const b = GeoPoint(latitude: 45.01, longitude: 11.01);
    const c = GeoPoint(latitude: 45.02, longitude: 11.02);

    controller
      ..addPoint(a)
      ..addPoint(b);
    await _flushAsync();
    final saved = container.read(routePlannerProvider);
    expect(saved.canSave, isTrue);

    controller.addPoint(c);
    final pending = container.read(routePlannerProvider);
    expect(pending.points, [a, b, c]);
    expect(controller.resetAfterSave(saved), isFalse);
    expect(container.read(routePlannerProvider), same(pending));

    await _flushAsync();
    final completed = container.read(routePlannerProvider);
    expect(completed.points, [a, b, c]);
    expect(completed.canSave, isTrue);
    expect(completed.canUndo, isTrue);
    controller.undo();
    await _flushAsync();
    expect(container.read(routePlannerProvider).points, [a, b]);
    expect(container.read(routePlannerProvider).canRedo, isTrue);

    final latest = container.read(routePlannerProvider);
    expect(controller.resetAfterSave(latest), isTrue);
    final empty = container.read(routePlannerProvider);
    expect(empty.points, isEmpty);
    expect(empty.geometry, isEmpty);
    expect(empty.canUndo, isFalse);
    expect(empty.canRedo, isFalse);
    expect(controller.resetAfterSave(saved), isFalse);
    expect(container.read(routePlannerProvider), same(empty));
  });

  test('save gate holds the original ticket until its receipt', () async {
    final container = containerWith(const StraightLineRoutingEngine());
    addTearDown(container.dispose);
    final planner = container.read(routePlannerProvider.notifier);
    planner
      ..addPoint(const GeoPoint(latitude: 45.0, longitude: 11.0))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01));
    await _flushAsync();
    final gate = container.read(routePlannerSaveProvider.notifier);
    final naming = gate.begin()!;
    expect(gate.begin(), isNull);
    gate.cancel(naming);
    expect(container.read(routePlannerSaveProvider).isBusy, isFalse);

    final ticket = gate.begin()!;
    final result = Completer<String>();
    var writes = 0;
    final pending = gate.commit(ticket, (snapshot) {
      expect(snapshot, same(ticket.snapshot));
      writes++;
      return result.future;
    });
    gate.cancel(ticket);
    expect(container.read(routePlannerSaveProvider).isBusy, isTrue);
    expect(gate.begin(), isNull);
    await gate.commit(ticket, (_) async {
      writes++;
      return 'unexpected';
    });
    expect(writes, 1);

    planner.addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02));
    await _flushAsync();
    final newer = container.read(routePlannerProvider);
    result.complete('saved-original');
    await pending;
    final saved = container.read(routePlannerSaveProvider);
    expect(saved.isBusy, isFalse);
    expect(saved.receipt!.outcome, RouteSaveOutcome.savedDraftRetained);
    expect(container.read(routePlannerProvider), same(newer));

    final retry = gate.begin()!;
    expect(gate.acknowledgeReceipt(saved.receipt!), isTrue);
    expect(container.read(routePlannerSaveProvider).ticket, same(retry));
    expect(gate.acknowledgeReceipt(saved.receipt!), isFalse);
    gate.cancel(retry);
  });

  test('changing route profile recalculates estimated duration', () async {
    final container = containerWith(const StraightLineRoutingEngine());
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45.0, longitude: 11.0))
      ..addPoint(const GeoPoint(latitude: 45.0, longitude: 11.05));
    await Future<void>.delayed(Duration.zero);

    final hikingDuration = container
        .read(routePlannerProvider)
        .estimatedDuration;

    controller.setProfile(RouteProfile.cycling);
    await Future<void>.delayed(Duration.zero);
    final cyclingDuration = container
        .read(routePlannerProvider)
        .estimatedDuration;

    expect(cyclingDuration, lessThan(hikingDuration));
  });

  test('planner replaces direct line with snapped geometry', () async {
    final container = containerWith(
      const _SnappedRoutingEngine(),
      elevationEngine: const _FakeElevationEngine(),
    );
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45.0, longitude: 11.0))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01));

    await Future<void>.delayed(Duration.zero);

    final state = container.read(routePlannerProvider);
    expect(state.isSnapped, isTrue);
    expect(state.geometry, hasLength(3));
    expect(state.distanceMeters, 1500);
    expect(state.routingSource, 'test-snap');
    expect(state.editHandles, hasLength(1));
    expect(state.points.first.latitude, closeTo(45.0002, 0.000001));
    expect(state.points.last.longitude, closeTo(11.0098, 0.000001));
    expect(state.hasElevation, isTrue);
    expect(state.ascentMeters, 25);
    expect(state.descentMeters, 5);
  });

  test('imports GPX geometry without rerouting and preserves elevation', () {
    final container = containerWith(const StraightLineRoutingEngine());
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    controller.importGpx(
      const GpxDocument(
        name: 'Imported trail',
        points: [
          GeoPoint(latitude: 45.0, longitude: 11.0, elevationMeters: 100),
          GeoPoint(latitude: 45.01, longitude: 11.01, elevationMeters: 130),
          GeoPoint(latitude: 45.02, longitude: 11.02, elevationMeters: 120),
        ],
      ),
    );

    final state = container.read(routePlannerProvider);
    expect(state.importedName, 'Imported trail');
    expect(state.geometry, hasLength(3));
    expect(state.points, hasLength(2));
    expect(state.routingSource, 'gpx');
    expect(state.hasElevation, isTrue);
    expect(state.ascentMeters, 30);
    expect(state.descentMeters, 10);

    expect(controller.reorderWaypoint(0, 1), isFalse);
    expect(container.read(routePlannerProvider), same(state));
    final exported = controller.exportGpx('Exported trail');
    expect(exported.name, 'Exported trail');
    expect(exported.points, hasLength(3));
    expect(exported.points[1].elevationMeters, 130);
  });

  test(
    'GPX export retains full geometry after bounded terrain resampling',
    () async {
      final container = containerWith(
        const StraightLineRoutingEngine(),
        elevationEngine: const _SampledElevationEngine(),
      );
      addTearDown(container.dispose);
      final controller = container.read(routePlannerProvider.notifier);
      final geometry = List<GeoPoint>.generate(
        121,
        (index) => GeoPoint(
          latitude: 45 + index * 0.0001,
          longitude: 11 + (index.isEven ? 0 : 0.001),
          elevationMeters: index == 0 ? 80 : null,
          timestamp: DateTime.utc(2026, 12, 1, 10, 0, index),
        ),
      );
      controller.importGpx(GpxDocument(name: 'Switchback', points: geometry));
      await _flushAsync();
      final state = container.read(routePlannerProvider);
      expect(state.elevationProfile.points, hasLength(100));
      expect(state.distanceMeters, calculateRouteDistanceMeters(geometry));
      final exported = controller.exportGpx('Switchback');
      expect(exported.points, hasLength(121));
      for (var index = 0; index < geometry.length; index++) {
        expect(exported.points[index].latitude, geometry[index].latitude);
        expect(exported.points[index].longitude, geometry[index].longitude);
        expect(exported.points[index].timestamp, geometry[index].timestamp);
      }
      expect(exported.points.first.elevationMeters, 80);
      expect(
        exported.points.where((point) => point.elevationMeters == null),
        isNotEmpty,
      );
      expect(state.geometry, orderedEquals(geometry));
      expect(
        state.geometryForPersistence.map((p) => p.elevationMeters),
        orderedEquals(exported.points.map((p) => p.elevationMeters)),
      );
    },
  );

  test('routing failure never leaves a fake straight-line route', () async {
    final container = containerWith(const _FailingRoutingEngine());
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45.0, longitude: 11.0))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01));

    await Future<void>.delayed(Duration.zero);

    final state = container.read(routePlannerProvider);
    expect(state.hasRoutingError, isTrue);
    expect(state.geometry, isEmpty);
    expect(state.distanceMeters, 0);
    expect(state.estimatedDuration, Duration.zero);
    expect(state.isSnapped, isFalse);
    expect(state.canSave, isFalse);
    expect(state.routingSource, 'unavailable');
  });

  test('reordering intermediate waypoints reroutes all legs and supports undo/redo', () async {
    final engine = _RecordingSnappedRoutingEngine();
    final container = containerWith(engine);
    addTearDown(container.dispose);
    final controller = container.read(routePlannerProvider.notifier);
    const a = GeoPoint(latitude: 45.00, longitude: 11.00);
    const b = GeoPoint(latitude: 45.01, longitude: 11.03);
    const c = GeoPoint(latitude: 45.02, longitude: 11.01);
    const d = GeoPoint(latitude: 45.03, longitude: 11.03);
    controller
      ..addPoint(a)
      ..addPoint(b)
      ..addPoint(c)
      ..addPoint(d);
    await _flushAsync();
    final before = container.read(routePlannerProvider);
    engine.requests.clear();
    for (final (index, offset) in [
      (0, 1),
      (3, -1),
      (1, -1),
      (2, 1),
      (1, 0),
      (1, 2),
      (-1, 1),
    ]) {
      expect(controller.reorderWaypoint(index, offset), isFalse);
    }
    expect(container.read(routePlannerProvider), same(before));
    expect(engine.requests, isEmpty);
    expect(controller.reorderWaypoint(1, 1), isTrue);
    final pending = container.read(routePlannerProvider);
    expect(pending.points, [a, c, b, d]);
    expect(pending.isRouting, isTrue);
    expect(pending.canSave, isFalse);
    expect(controller.reorderWaypoint(2, -1), isFalse);
    await _flushAsync();
    expect(engine.requests.single.points, [a, c, b, d]);
    final reordered = container.read(routePlannerProvider);
    expect(reordered.geometry, containsAllInOrder([a, c, b, d]));
    expect(reordered.distanceMeters, isNot(before.distanceMeters));
    expect(
      reordered.estimatedDuration,
      Duration(seconds: reordered.distanceMeters.round()),
    );
    expect(reordered.canSave, isTrue);
    controller.undo();
    await _flushAsync();
    expect(container.read(routePlannerProvider).points, [a, b, c, d]);
    controller.redo();
    await _flushAsync();
    expect(container.read(routePlannerProvider).points, [a, c, b, d]);
    engine._failNextRequest = true;
    expect(controller.reorderWaypoint(2, -1), isTrue);
    await _flushAsync();
    final failed = container.read(routePlannerProvider);
    expect(failed.hasRoutingError, isTrue);
    expect(failed.geometry, isEmpty);
    expect(failed.estimatedDuration, Duration.zero);
    expect(failed.canSave, isFalse);
    controller.undo();
    await _flushAsync();
    expect(container.read(routePlannerProvider).points, [a, c, b, d]);
    expect(container.read(routePlannerProvider).canSave, isTrue);
  });

  test('moving a waypoint reroutes only its neighboring span', () async {
    // Provider distance can differ from its geometry length.
    final engine = _RecordingSnappedRoutingEngine()..distanceMultiplier = 1.5;
    final container = containerWith(engine);
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45.00, longitude: 11.00))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01))
      ..addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02))
      ..addPoint(const GeoPoint(latitude: 45.03, longitude: 11.03));
    await _flushAsync();

    expect(container.read(routePlannerProvider).isSnapped, isTrue);
    engine.requests.clear();

    controller.movePoint(
      1,
      const GeoPoint(latitude: 45.012, longitude: 11.008),
    );
    await _flushAsync();

    expect(engine.requests, hasLength(1));
    expect(engine.requests.single.points, hasLength(3));
    final rerouted = container.read(routePlannerProvider);
    expect(rerouted.points, hasLength(4));
    expect(rerouted.editHandles, hasLength(3));
    expect(rerouted.canSave, isTrue);
    expect(
      (rerouted.estimatedDuration.inSeconds - rerouted.distanceMeters).abs(),
      lessThan(2),
      reason:
          'Unaffected duration is proportional to cached geometry, '
          'and the new span uses its provider duration.',
    );
  });

  test('removing an endpoint retains a proportional provider ETA', () async {
    final engine = _RecordingSnappedRoutingEngine()..distanceMultiplier = 1.5;
    final container = containerWith(engine);
    addTearDown(container.dispose);
    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45, longitude: 11))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01))
      ..addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02));
    await _flushAsync();
    final baseline = container.read(routePlannerProvider);
    expect(baseline.canSave, isTrue);
    expect(
      baseline.distanceMeters,
      greaterThan(calculateRouteDistanceMeters(baseline.geometry)),
    );
    engine.requests.clear();

    controller.removePoint(2);
    await _flushAsync();

    final remaining = container.read(routePlannerProvider);
    expect(engine.requests, isEmpty);
    expect(remaining.canSave, isTrue);
    expect(remaining.points, hasLength(2));
    expect(
      (remaining.estimatedDuration.inSeconds - remaining.distanceMeters).abs(),
      lessThan(2),
    );
  });

  for (final invalid in [Duration.zero, const Duration(seconds: -1)]) {
    test('partial reroute falls back for invalid span ETA: $invalid', () async {
      final engine = _RecordingSnappedRoutingEngine();
      final container = containerWith(engine);
      addTearDown(container.dispose);
      final controller = container.read(routePlannerProvider.notifier);
      controller
        ..addPoint(const GeoPoint(latitude: 45, longitude: 11))
        ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01));
      await _flushAsync();
      final baseline = container.read(routePlannerProvider);
      engine.nextDuration = invalid;
      engine.requests.clear();

      controller.addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02));
      await _flushAsync();

      final extended = container.read(routePlannerProvider);
      expect(engine.requests, hasLength(1));
      expect(extended.canSave, isTrue);
      final oldGeometryDistance = calculateRouteDistanceMeters(
        baseline.geometry,
      );
      final addedDistance = extended.distanceMeters - oldGeometryDistance;
      // Default hiking fallback is 4.5 km/h, i.e. 0.8 seconds per metre.
      final expected =
          baseline.estimatedDuration.inSeconds + (addedDistance * 0.8).round();
      expect(extended.estimatedDuration.inSeconds, closeTo(expected, 2));
    });
  }

  test('partial reroute falls back for missing baseline ETA', () async {
    final engine = _RecordingSnappedRoutingEngine()
      ..nextDuration = Duration.zero;
    final container = containerWith(engine);
    addTearDown(container.dispose);
    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45, longitude: 11))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01));
    await _flushAsync();
    final baseline = container.read(routePlannerProvider);
    expect(baseline.estimatedDuration, Duration.zero);
    engine.requests.clear();

    controller.addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02));
    await _flushAsync();

    final extended = container.read(routePlannerProvider);
    expect(engine.requests, hasLength(1));
    expect(extended.canSave, isTrue);
    final oldDistance = calculateRouteDistanceMeters(baseline.geometry);
    final addedDistance = extended.distanceMeters - oldDistance;
    final expected = (oldDistance * 0.8).round() + addedDistance.round();
    expect(extended.estimatedDuration.inSeconds, closeTo(expected, 2));
  });

  test('partial ETA overflow falls back to one full route', () async {
    const limit = Duration(seconds: 9007199254);
    final engine = _RecordingSnappedRoutingEngine()..nextDuration = limit;
    final container = containerWith(engine);
    addTearDown(container.dispose);
    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45, longitude: 11))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01));
    await _flushAsync();
    expect(container.read(routePlannerProvider).estimatedDuration, limit);
    engine.requests.clear();
    engine.nextDuration = limit;

    controller.addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02));
    await _flushAsync();

    expect(engine.requests.map((request) => request.points.length), [2, 3]);
    final extended = container.read(routePlannerProvider);
    expect(extended.canSave, isTrue);
    expect(
      extended.estimatedDuration.inSeconds,
      closeTo(extended.distanceMeters, 2),
    );
    expect(extended.estimatedDuration, lessThan(limit));
  });

  test(
    'coincident partial route preserves zero ETA without extra routing',
    () async {
      final engine = _RecordingSnappedRoutingEngine();
      final container = containerWith(engine);
      addTearDown(container.dispose);
      final controller = container.read(routePlannerProvider.notifier);
      const point = GeoPoint(latitude: 45, longitude: 11);
      controller
        ..addPoint(point)
        ..addPoint(point);
      await _flushAsync();
      expect(
        container.read(routePlannerProvider).estimatedDuration,
        Duration.zero,
      );
      engine.requests.clear();

      controller.addPoint(point);
      await _flushAsync();

      expect(engine.requests, hasLength(1));
      final extended = container.read(routePlannerProvider);
      expect(extended.estimatedDuration, Duration.zero);
      expect(extended.distanceMeters, 0);
      expect(extended.isSnapped, isTrue);
      expect(extended.hasRoutingError, isFalse);
      expect(extended.canSave, isFalse);
    },
  );

  for (final resnapStart in [true, false]) {
    test('disconnected partial reroute falls back to one full route '
        '(resnapStart=$resnapStart)', () async {
      final engine = _RecordingSnappedRoutingEngine();
      final container = containerWith(engine);
      addTearDown(container.dispose);

      const a = GeoPoint(latitude: 45.00, longitude: 11.00);
      const b = GeoPoint(latitude: 45.01, longitude: 11.01);
      const c = GeoPoint(latitude: 45.02, longitude: 11.02);
      const d = GeoPoint(latitude: 45.03, longitude: 11.03);
      const aMoved = GeoPoint(latitude: 45.001, longitude: 11.00);
      final controller = container.read(routePlannerProvider.notifier);
      controller
        ..addPoint(a)
        ..addPoint(b)
        ..addPoint(c);
      await _flushAsync();
      expect(container.read(routePlannerProvider).canSave, isTrue);
      engine.requests.clear();
      engine.resnapFirstNextRequest = resnapStart;
      engine.resnapLastNextRequest = !resnapStart;

      if (resnapStart) {
        controller.addPoint(d);
      } else {
        controller.movePoint(0, aMoved);
      }
      await _flushAsync();

      expect(engine.requests, hasLength(2));
      expect(engine.requests.first.points, resnapStart ? [c, d] : [aMoved, b]);
      final expected = resnapStart ? [a, b, c, d] : [aMoved, b, c];
      expect(engine.requests.last.points, expected);
      final state = container.read(routePlannerProvider);
      expect(state.points, expected);
      expect(state.geometry, containsAllInOrder(expected));
      expect(state.isSnapped, isTrue);
      expect(state.canSave, isTrue);
      expect(state.hasRoutingError, isFalse);
    });
  }

  test('failed fallback after broken seam blocks saving', () async {
    final engine = _RecordingSnappedRoutingEngine();
    final container = containerWith(engine);
    addTearDown(container.dispose);
    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45, longitude: 11))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01));
    await _flushAsync();
    expect(container.read(routePlannerProvider).canSave, isTrue);
    engine.requests.clear();
    engine.resnapFirstNextRequest = true;
    engine.failAfterResnap = true;

    controller.addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02));
    await _flushAsync();

    expect(engine.requests.map((request) => request.points.length), [2, 3]);
    final state = container.read(routePlannerProvider);
    expect(state.hasRoutingError, isTrue);
    expect(state.canSave, isFalse);
    expect(state.isSnapped, isFalse);
    expect(state.geometry, isEmpty);
    expect(state.distanceMeters, 0);
  });

  test('inserting a point near the route reroutes only one old leg', () async {
    final engine = _RecordingSnappedRoutingEngine();
    final container = containerWith(engine);
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45.00, longitude: 11.00))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01))
      ..addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02));
    await _flushAsync();
    engine.requests.clear();

    controller.insertPointNearRoute(
      const GeoPoint(latitude: 45.005, longitude: 11.006),
    );
    await _flushAsync();

    expect(engine.requests, hasLength(1));
    expect(engine.requests.single.points, hasLength(3));
    expect(container.read(routePlannerProvider).points, hasLength(4));
    expect(container.read(routePlannerProvider).editHandles, hasLength(3));
    expect(container.read(routePlannerProvider).isSnapped, isTrue);
  });

  test('removing an endpoint reuses unaffected cached route legs', () async {
    final engine = _RecordingSnappedRoutingEngine();
    final container = containerWith(engine);
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45.00, longitude: 11.00))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01))
      ..addPoint(const GeoPoint(latitude: 45.02, longitude: 11.02));
    await _flushAsync();
    engine.requests.clear();

    controller.removePoint(0);
    await _flushAsync();

    expect(engine.requests, isEmpty);
    expect(container.read(routePlannerProvider).points, hasLength(2));
    expect(
      container.read(routePlannerProvider).geometry.length,
      greaterThan(1),
    );
    expect(container.read(routePlannerProvider).canUndo, isTrue);
  });

  test('trace becomes one undoable snapped planner operation', () async {
    final engine = _RecordingSnappedRoutingEngine();
    final container = containerWith(engine);
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    final accepted = controller.addTrace([
      for (var index = 0; index <= 30; index++)
        GeoPoint(
          latitude: 45.0 + index * 0.00002,
          longitude: 11.0 + index * 0.00008,
        ),
    ]);
    await _flushAsync();

    final routed = container.read(routePlannerProvider);
    expect(accepted, isTrue);
    expect(routed.isSnapped, isTrue);
    expect(routed.points.length, greaterThanOrEqualTo(2));
    expect(routed.points.length, lessThan(31));
    expect(routed.canUndo, isTrue);
    expect(engine.requests, hasLength(1));

    controller.undo();
    await _flushAsync();

    expect(container.read(routePlannerProvider).points, isEmpty);
  });

  test('trace extension reroutes only the appended span', () async {
    final engine = _RecordingSnappedRoutingEngine();
    final container = containerWith(engine);
    addTearDown(container.dispose);

    final controller = container.read(routePlannerProvider.notifier);
    controller
      ..addPoint(const GeoPoint(latitude: 45.0, longitude: 11.0))
      ..addPoint(const GeoPoint(latitude: 45.01, longitude: 11.01));
    await _flushAsync();
    final previous = container.read(routePlannerProvider).points;
    engine.requests.clear();

    final accepted = controller.addTrace([
      previous.last,
      const GeoPoint(latitude: 45.015, longitude: 11.016),
      const GeoPoint(latitude: 45.02, longitude: 11.022),
    ]);
    await _flushAsync();

    expect(accepted, isTrue);
    expect(engine.requests, hasLength(1));
    expect(engine.requests.single.points.first, previous.last);
    expect(container.read(routePlannerProvider).points.length, greaterThan(2));
    expect(container.read(routePlannerProvider).isSnapped, isTrue);
  });

  test('trace with fewer than two samples is rejected without history', () {
    final engine = _RecordingSnappedRoutingEngine();
    final container = containerWith(engine);
    addTearDown(container.dispose);

    final accepted = container.read(routePlannerProvider.notifier).addTrace(
      const [GeoPoint(latitude: 45.0, longitude: 11.0)],
    );

    expect(accepted, isFalse);
    expect(container.read(routePlannerProvider).points, isEmpty);
    expect(container.read(routePlannerProvider).canUndo, isFalse);
    expect(engine.requests, isEmpty);
  });

  test('distance helper returns zero for fewer than two points', () {
    expect(calculateDistanceMeters(const []), 0);
    expect(
      calculateDistanceMeters(const [
        GeoPoint(latitude: 45.0, longitude: 11.0),
      ]),
      0,
    );
  });
}

class _SnappedRoutingEngine implements RoutingEngine {
  const _SnappedRoutingEngine();

  @override
  String get engineId => 'test-snap';

  @override
  Future<RoutePlan> calculate(RouteRequest request) async {
    return RoutePlan(
      geometry: const [
        GeoPoint(latitude: 45.0, longitude: 11.0),
        GeoPoint(latitude: 45.005, longitude: 11.003),
        GeoPoint(latitude: 45.01, longitude: 11.01),
      ],
      distanceMeters: 1500,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: const Duration(minutes: 20),
      profile: request.profile,
      isSnapped: true,
      routingSource: engineId,
      snappedWaypoints: const [
        GeoPoint(latitude: 45.0002, longitude: 11.0002),
        GeoPoint(latitude: 45.0098, longitude: 11.0098),
      ],
    );
  }
}

class _SampledElevationEngine implements ElevationEngine {
  const _SampledElevationEngine();

  @override
  String get engineId => 'test-sampled-elevation';

  @override
  Future<ElevationProfile> resolve(List<GeoPoint> points) async {
    return buildElevationProfile(
      resampleRouteByDistance(
        points,
        maxPoints: 100,
      ).map((point) => point.copyWith(elevationMeters: 200)).toList(),
      source: engineId,
    );
  }
}

class _FakeElevationEngine implements ElevationEngine {
  const _FakeElevationEngine();

  @override
  String get engineId => 'test-elevation';

  @override
  Future<ElevationProfile> resolve(List<GeoPoint> points) async {
    final elevated = [
      points.first.copyWith(elevationMeters: 100),
      points[1].copyWith(elevationMeters: 125),
      points.last.copyWith(elevationMeters: 120),
    ];
    return buildElevationProfile(
      elevated,
      source: engineId,
      noiseThresholdMeters: 0,
    );
  }
}

class _FailingRoutingEngine implements RoutingEngine {
  const _FailingRoutingEngine();

  @override
  String get engineId => 'test-failure';

  @override
  Future<RoutePlan> calculate(RouteRequest request) {
    throw const RoutingException('network unavailable');
  }
}

Future<void> _flushAsync() async {
  for (var index = 0; index < 5; index++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _RecordingSnappedRoutingEngine implements RoutingEngine {
  final List<RouteRequest> requests = [];
  bool resnapFirstNextRequest = false;
  bool resnapLastNextRequest = false;
  bool failAfterResnap = false;
  bool _failNextRequest = false;
  double distanceMultiplier = 1;
  Duration? nextDuration;

  @override
  String get engineId => 'recording-snap';

  @override
  Future<RoutePlan> calculate(RouteRequest request) async {
    requests.add(request);
    if (_failNextRequest) {
      _failNextRequest = false;
      throw const RoutingException('network unavailable');
    }
    final points = [...request.points];
    if (resnapFirstNextRequest || resnapLastNextRequest) {
      final index = resnapFirstNextRequest ? 0 : points.length - 1;
      points[index] = points[index].copyWith(
        latitude: points[index].latitude + 0.001,
      );
      resnapFirstNextRequest = false;
      resnapLastNextRequest = false;
      _failNextRequest = failAfterResnap;
    }
    final geometry = <GeoPoint>[];
    for (var index = 0; index < points.length; index++) {
      final current = points[index];
      if (index == 0) {
        geometry.add(current);
        continue;
      }
      final previous = points[index - 1];
      geometry
        ..add(
          GeoPoint(
            latitude: (previous.latitude + current.latitude) / 2,
            longitude: (previous.longitude + current.longitude) / 2,
          ),
        )
        ..add(current);
    }

    final distance = calculateRouteDistanceMeters(geometry);
    final duration = nextDuration ?? Duration(seconds: distance.round());
    nextDuration = null;
    return RoutePlan(
      geometry: List<GeoPoint>.unmodifiable(geometry),
      distanceMeters: distance * distanceMultiplier,
      ascentMeters: 0,
      descentMeters: 0,
      estimatedDuration: duration,
      profile: request.profile,
      isSnapped: true,
      routingSource: engineId,
      snappedWaypoints: List<GeoPoint>.unmodifiable(points),
    );
  }
}
