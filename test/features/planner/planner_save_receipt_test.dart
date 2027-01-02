import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/database/app_database.dart';
import 'package:trail_path/core/database/database_providers.dart';
import 'package:trail_path/core/domain/elevation_math.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/localization/app_localizations.dart';
import 'package:trail_path/core/services/service_contracts.dart';
import 'package:trail_path/core/services/service_providers.dart';
import 'package:trail_path/features/planner/application/route_planner_controller.dart';
import 'package:trail_path/features/planner/presentation/planner_screen.dart';

const _first = GpxDocument(
  name: 'First trail',
  points: [
    GeoPoint(latitude: 45.0, longitude: 11.0, elevationMeters: 100),
    GeoPoint(latitude: 45.01, longitude: 11.01, elevationMeters: 120),
  ],
);
const _second = GpxDocument(
  name: 'Second trail',
  points: [
    GeoPoint(latitude: 46.0, longitude: 12.0, elevationMeters: 100),
    GeoPoint(latitude: 46.01, longitude: 12.01, elevationMeters: 130),
  ],
);

class _SparseTerrainEngine implements ElevationEngine {
  const _SparseTerrainEngine();

  @override
  String get engineId => 'test-sparse-terrain';

  @override
  Future<ElevationProfile> resolve(List<GeoPoint> points) async =>
      buildElevationProfile([
        GeoPoint(
          latitude: points.first.latitude,
          longitude: points.first.longitude,
          elevationMeters: 900,
        ),
        GeoPoint(
          latitude: points.last.latitude,
          longitude: points.last.longitude,
          elevationMeters: 250,
        ),
      ], source: engineId);
}

class _SaveDatabase implements AppDatabase {
  final receipts = <Completer<String>>[];
  final geometries = <List<GeoPoint>>[];
  final names = <String>[];

  @override
  Future<String> savePlannedRoute({
    required String name,
    required String profile,
    required List<GeoPoint> waypointsData,
    required List<GeoPoint> geometryData,
    required double distanceMeters,
    required double ascentMeters,
    required double descentMeters,
    required Duration estimatedDuration,
  }) {
    names.add(name);
    geometries.add(List<GeoPoint>.of(geometryData));
    final receipt = Completer<String>();
    receipts.add(receipt);
    return receipt.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const strings = AppLocalizations(Locale('it'));

  Future<ProviderContainer> mount(
    WidgetTester tester,
    _SaveDatabase database,
    ValueNotifier<bool> visible, {
    GpxDocument initial = _first,
    ElevationEngine? elevationEngine,
  }) async {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        if (elevationEngine != null)
          elevationEngineProvider.overrideWithValue(elevationEngine),
      ],
    );
    addTearDown(container.dispose);
    container.read(routePlannerProvider.notifier).importGpx(initial);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: visible,
              builder: (_, shown, _) =>
                  shown ? const PlannerScreen() : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Finder saveButton() => find.ancestor(
    of: find.text(strings.saveRoute),
    matching: find.byWidgetPredicate((widget) => widget is FilledButton),
  );

  Future<void> beginSave(WidgetTester tester, {String? editedName}) async {
    await tester.ensureVisible(saveButton());
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    if (editedName != null) {
      await tester.enterText(find.byType(TextFormField), editedName);
    }
    await tester.tap(find.widgetWithText(FilledButton, strings.save));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'save sends original geometry instead of sparse terrain profile',
    (tester) async {
      final database = _SaveDatabase();
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      final geometry = List<GeoPoint>.generate(
        121,
        (index) => GeoPoint(
          latitude: 45 + index * 0.0001,
          longitude: 11 + (index.isEven ? 0 : 0.001),
          elevationMeters: index == 0 ? 80 : null,
          timestamp: DateTime.utc(2026, 12, 1, 10, 0, index),
        ),
      );
      final container = await mount(
        tester,
        database,
        visible,
        initial: GpxDocument(name: 'Full switchback', points: geometry),
        elevationEngine: const _SparseTerrainEngine(),
      );
      final state = container.read(routePlannerProvider);
      expect(state.elevationProfile.points, hasLength(2));

      await beginSave(tester);
      final saved = database.geometries.single;
      expect(saved, hasLength(121));
      for (var index = 0; index < geometry.length; index++) {
        expect(saved[index].latitude, geometry[index].latitude);
        expect(saved[index].longitude, geometry[index].longitude);
        expect(saved[index].timestamp, geometry[index].timestamp);
      }
      expect(saved.first.elevationMeters, 80);
      expect(saved[1].elevationMeters, isNull);
      expect(saved.last.elevationMeters, 250);
      visible.value = false;
      await tester.pumpAndSettle();
      database.receipts.single.complete('saved-full-switchback');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a delayed receipt cannot erase a newer route draft', (
    tester,
  ) async {
    final database = _SaveDatabase();
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    final container = await mount(tester, database, visible);
    final controller = container.read(routePlannerProvider.notifier);

    await beginSave(tester, editedName: '  Edited first trail  ');
    expect(database.receipts, hasLength(1));
    expect(database.names.single, 'Edited first trail');
    expect(database.geometries.single, orderedEquals(_first.points));
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);

    visible.value = false; // HomeShell disposes the tab's PlannerScreen.
    await tester.pumpAndSettle();
    expect(container.read(routePlannerSaveProvider).isBusy, isTrue);
    visible.value = true;
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
    expect(database.receipts, hasLength(1));

    visible.value = false;
    await tester.pumpAndSettle();
    controller.importGpx(_second);
    final newer = container.read(routePlannerProvider);
    database.receipts.single.complete('saved-first');
    await tester.pumpAndSettle();
    expect(container.read(routePlannerSaveProvider).isBusy, isFalse);
    expect(
      container.read(routePlannerSaveProvider).receipt!.outcome,
      RouteSaveOutcome.savedDraftRetained,
    );
    expect(container.read(routePlannerProvider), same(newer));
    visible.value = true;
    await tester.pumpAndSettle();

    expect(container.read(routePlannerProvider), same(newer));
    expect(container.read(routePlannerProvider).geometry, _second.points);
    expect(find.text(strings.routeSavedDraftRetained), findsOneWidget);
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);
    expect(database.receipts, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel and rejected receipt release the save gate', (
    tester,
  ) async {
    final database = _SaveDatabase();
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    final container = await mount(tester, database, visible);
    final original = container.read(routePlannerProvider);

    await tester.ensureVisible(saveButton());
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, strings.cancel));
    await tester.pumpAndSettle();
    expect(database.receipts, isEmpty);
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);
    expect(tester.takeException(), isNull);

    await beginSave(tester);
    expect(database.names.single, _first.name);
    visible.value = false;
    await tester.pumpAndSettle();
    database.receipts.single.completeError(StateError('disk failure'));
    await tester.pumpAndSettle();
    expect(container.read(routePlannerSaveProvider).isBusy, isFalse);
    expect(
      container.read(routePlannerSaveProvider).receipt!.outcome,
      RouteSaveOutcome.failed,
    );
    expect(container.read(routePlannerProvider), same(original));
    visible.value = true;
    await tester.pumpAndSettle();
    expect(find.text(strings.routeSaveFailed), findsOneWidget);
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await beginSave(tester);
    expect(database.receipts, hasLength(2));
    visible.value = false;
    await tester.pumpAndSettle();
    database.receipts.last.complete('saved');
    await tester.pumpAndSettle();
    expect(container.read(routePlannerProvider).points, isEmpty);
    expect(container.read(routePlannerProvider).geometry, isEmpty);
    expect(
      container.read(routePlannerSaveProvider).receipt!.outcome,
      RouteSaveOutcome.saved,
    );
    visible.value = true;
    await tester.pumpAndSettle();
    expect(find.text(strings.routeSaved), findsOneWidget);
    expect(container.read(routePlannerSaveProvider).receipt, isNull);
    expect(tester.takeException(), isNull);
  });
}
