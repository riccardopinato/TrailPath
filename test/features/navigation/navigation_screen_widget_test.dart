import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/database/app_database.dart';
import 'package:trail_path/core/database/database_providers.dart';
import 'package:trail_path/core/domain/battery_policy.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/services/service_contracts.dart';
import 'package:trail_path/core/services/service_providers.dart';
import 'package:trail_path/features/navigation/application/active_navigation_controller.dart';
import 'package:trail_path/features/navigation/presentation/navigation_screen.dart';

void main() {
  test(
    'closing navigation during voice setup never starts background GPS',
    () async {
      final database = AppDatabase.memory();
      final engine = _FakeNavigationEngine();
      final feedback = _DeferredNavigationFeedback();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          navigationEngineProvider.overrideWithValue(engine),
          navigationFeedbackProvider.overrideWithValue(feedback),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await engine.dispose();
        await database.close();
      });
      final controller = container.read(activeNavigationProvider.notifier);
      const route = RoutePlan(
        geometry: [
          GeoPoint(latitude: 45.0, longitude: 11.0),
          GeoPoint(latitude: 45.01, longitude: 11.01),
        ],
        distanceMeters: 1500,
        ascentMeters: 40,
        descentMeters: 20,
        estimatedDuration: Duration(minutes: 20),
        profile: RouteProfile.hiking,
      );
      final starting = controller.start(route, 'en');
      await feedback.entered.future;
      final stopping = controller.stop();
      feedback.release.complete();
      await Future.wait([starting, stopping]);
      expect(engine.started, isFalse);
      expect(container.read(activeNavigationProvider).isActive, isFalse);
    },
  );

  test('a terminal GPS event during start is not overwritten', () async {
    final database = AppDatabase.memory();
    final engine = _FakeNavigationEngine(endDuringStart: true);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        navigationEngineProvider.overrideWithValue(engine),
        navigationFeedbackProvider.overrideWithValue(
          const _SilentNavigationFeedback(),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await engine.dispose();
      await database.close();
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
    await container.read(activeNavigationProvider.notifier).start(route, 'en');
    final state = container.read(activeNavigationProvider);
    expect(state.isActive, isFalse);
    expect(state.event?.type, NavigationEventType.stopped);
    expect(state.error, contains('Location updates stopped'));
  });

  testWidgets('navigation starts after localization dependencies are ready', (
    tester,
  ) async {
    final database = AppDatabase.memory();
    final engine = _FakeNavigationEngine();
    addTearDown(database.close);
    addTearDown(engine.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          navigationEngineProvider.overrideWithValue(engine),
          navigationFeedbackProvider.overrideWithValue(
            const _SilentNavigationFeedback(),
          ),
        ],
        child: MaterialApp(
          home: NavigationScreen(
            routeName: 'Test route',
            route: RoutePlan(
              geometry: const [
                GeoPoint(latitude: 45.0, longitude: 11.0),
                GeoPoint(latitude: 45.01, longitude: 11.01),
              ],
              distanceMeters: 1500,
              ascentMeters: 40,
              descentMeters: 20,
              estimatedDuration: const Duration(minutes: 20),
              profile: RouteProfile.hiking,
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Test route'), findsOneWidget);
    expect(engine.started, isTrue);
    expect(tester.takeException(), isNull);

    engine.endLocationStream();
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Posizione temporaneamente non disponibile'),
      findsOneWidget,
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _FakeNavigationEngine implements NavigationEngine {
  _FakeNavigationEngine({this.endDuringStart = false});

  final bool endDuringStart;

  final StreamController<NavigationEvent> _controller =
      StreamController<NavigationEvent>.broadcast();

  bool started = false;

  @override
  Stream<NavigationEvent> get events => _controller.stream;

  void endLocationStream() {
    _controller.add(const NavigationEvent(type: NavigationEventType.stopped));
    _controller.addError(StateError('Location updates stopped'));
  }

  @override
  Future<void> start(
    RoutePlan route, {
    BatteryMode mode = BatteryMode.balanced,
  }) async {
    started = true;
    _controller.add(
      NavigationEvent(
        type: NavigationEventType.started,
        routeDistanceMeters: route.distanceMeters,
        remainingMeters: route.distanceMeters,
      ),
    );
    if (endDuringStart) {
      endLocationStream();
      // Deliberately deliver the events before the start Future completes.
      await Future<void>.delayed(Duration.zero);
    }
  }

  @override
  Future<void> setBatteryMode(BatteryMode mode) async {}

  @override
  Future<void> stop() async {
    if (!_controller.isClosed) {
      _controller.add(const NavigationEvent(type: NavigationEventType.stopped));
    }
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

class _SilentNavigationFeedback implements NavigationFeedback {
  const _SilentNavigationFeedback();

  @override
  Future<void> alert() async {}

  @override
  Future<void> configure(String languageCode) async {}

  @override
  Future<void> speak(String message) async {}

  @override
  Future<void> stop() async {}
}

class _DeferredNavigationFeedback extends _SilentNavigationFeedback {
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> configure(String languageCode) async {
    entered.complete();
    await release.future;
  }
}
