import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/domain/elevation_math.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/localization/app_localizations.dart';
import 'package:trail_path/features/planner/application/route_planner_controller.dart';
import 'package:trail_path/features/planner/presentation/planner_screen.dart';

void main() {
  testWidgets(
    'native planner summary keeps map and actions reachable at 360x640 with large text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const strings = AppLocalizations(Locale('it'));
      const a = GeoPoint(latitude: 45.0, longitude: 11.0, elevationMeters: 100);
      const b = GeoPoint(
        latitude: 45.01,
        longitude: 11.02,
        elevationMeters: 140,
      );
      const c = GeoPoint(
        latitude: 45.02,
        longitude: 11.04,
        elevationMeters: 120,
      );
      const d = GeoPoint(
        latitude: 45.03,
        longitude: 11.05,
        elevationMeters: 150,
      );
      const planner = RoutePlannerState(
        points: [a, b, c, d],
        geometry: [a, b, c, d],
        distanceMeters: 5000,
        estimatedDuration: Duration(hours: 1),
        isSnapped: true,
        routingSource: 'test',
        elevationProfile: ElevationProfile(
          points: [a, b, c, d],
          samples: [
            ElevationSample(point: a, distanceMeters: 0, gradePercent: 0),
            ElevationSample(point: b, distanceMeters: 1700, gradePercent: 2),
            ElevationSample(point: c, distanceMeters: 3400, gradePercent: -1),
            ElevationSample(point: d, distanceMeters: 5000, gradePercent: 2),
          ],
          ascentMeters: 70,
          descentMeters: 20,
          minElevationMeters: 100,
          maxElevationMeters: 150,
        ),
      );
      var mapTaps = 0;
      var moves = 0;
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => mapTaps++,
                    child: const ColoredBox(color: Colors.white),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: SafeArea(
                    top: false,
                    minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: PlannerCard(
                      strings: strings,
                      planner: planner,
                      position: null,
                      locationReady: true,
                      onProfileChanged: (_) {},
                      selectedWaypointIndex: 1,
                      routeSelected: true,
                      draggingFeature: false,
                      onRemoveWaypoint: () {},
                      onMoveEarlier: null,
                      onMoveLater: () => moves++,
                      onClear: () {},
                      onImport: () {},
                      onShare: () {},
                      onSave: () => saves++,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.byType(PlannerCard)).dy, greaterThan(180));
      await tester.tapAt(const Offset(180, 90));
      expect(mapTaps, 1);
      final move = find.byTooltip(strings.moveWaypointLater);
      await tester.ensureVisible(move);
      await tester.pumpAndSettle();
      await tester.tap(move);
      expect(moves, 1);
      final elevation = find.text(strings.elevationProfile);
      await tester.ensureVisible(elevation);
      await tester.pumpAndSettle();
      expect(elevation, findsOneWidget);
      final save = find.widgetWithText(FilledButton, strings.saveRoute);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      expect(saves, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'elevation inspection selects distance and focuses the same point',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const strings = AppLocalizations(Locale('en'));
      const a = GeoPoint(latitude: 45, longitude: 11, elevationMeters: 100);
      const b = GeoPoint(latitude: 45.001, longitude: 11, elevationMeters: 140);
      const c = GeoPoint(latitude: 45.01, longitude: 11, elevationMeters: 120);
      final focused = <ElevationSample>[];

      Future<void> pumpCard(List<GeoPoint> points) async {
        final profile = buildElevationProfile(points, source: 'synthetic GPX');
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: PlannerCard(
                  strings: strings,
                  planner: RoutePlannerState(
                    points: points,
                    geometry: points,
                    distanceMeters: profile.samples.last.distanceMeters,
                    isSnapped: true,
                    elevationProfile: profile,
                  ),
                  position: null,
                  locationReady: true,
                  onProfileChanged: (_) {},
                  selectedWaypointIndex: null,
                  routeSelected: false,
                  draggingFeature: false,
                  onRemoveWaypoint: null,
                  onMoveEarlier: null,
                  onMoveLater: null,
                  onClear: () {},
                  onImport: () {},
                  onShare: () {},
                  onSave: () {},
                  onElevationSampleFocused: focused.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpCard([a, b, c]);
      final chart = find.byKey(const ValueKey('elevation-profile-chart'));
      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      final chartSemantics = find.ancestor(
        of: chart,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == strings.elevationProfile,
        ),
      );
      final initial = tester.widget<Semantics>(chartSemantics).properties;
      expect(initial.value, endsWith('100 m'));
      expect(initial.increasedValue, endsWith('140 m'));
      expect(initial.decreasedValue, isNull);
      expect(initial.onIncrease, isNotNull);
      expect(initial.onDecrease, isNull);
      final rect = tester.getRect(chart);
      await tester.tapAt(Offset(rect.left + rect.width * 0.1, rect.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('140 m'), findsOneWidget);
      final middle = tester.widget<Semantics>(chartSemantics).properties;
      expect(middle.value, endsWith('140 m'));
      expect(middle.increasedValue, endsWith('120 m'));
      expect(middle.decreasedValue, endsWith('100 m'));
      expect(middle.onIncrease, isNotNull);
      expect(middle.onDecrease, isNotNull);
      final focus = find.text(strings.showElevationOnMap);
      await tester.ensureVisible(focus);
      await tester.pumpAndSettle();
      await tester.tap(focus);
      expect(focused.single.point, b);
      expect(focused.single.point.elevationMeters, 140);

      // Replacing geometry with a different profile of the same sample count
      // must clear the old selection/focus action rather than reuse its index.
      await pumpCard([
        a,
        const GeoPoint(latitude: 45.002, longitude: 11, elevationMeters: 170),
        c,
      ]);
      expect(focus, findsNothing);
      expect(focused, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
}
