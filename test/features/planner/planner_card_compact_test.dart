import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
