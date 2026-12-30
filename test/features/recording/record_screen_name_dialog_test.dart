import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/localization/app_localizations.dart';
import 'package:trail_path/features/recording/application/recording_controller.dart';
import 'package:trail_path/features/recording/presentation/record_screen.dart';

class _RecordingFixture extends RecordingController {
  final savedNames = <String>[];

  @override
  RecordingState build() => const RecordingState(
    activityId: 'recording-1',
    snapshot: TrackRecorderSnapshot(
      status: TrackRecorderStatus.paused,
      points: [
        GeoPoint(latitude: 45, longitude: 11),
        GeoPoint(latitude: 45.01, longitude: 11.01),
      ],
      distanceMeters: 100,
      elapsed: Duration(minutes: 2),
    ),
  );

  @override
  Future<void> checkRecovery() async {}

  @override
  Future<bool> finish(String name) async {
    savedNames.add(name);
    state = const RecordingState();
    return true;
  }
}

void main() {
  const strings = AppLocalizations(Locale('it'));

  Future<_RecordingFixture> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = _RecordingFixture();
    final container = ProviderContainer(
      overrides: [recordingControllerProvider.overrideWith(() => fixture)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: RecordScreen())),
      ),
    );
    await tester.pumpAndSettle();
    return fixture;
  }

  Future<void> showName(WidgetTester tester) async {
    final finish = find.ancestor(
      of: find.text(strings.finish),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    await tester.ensureVisible(finish);
    await tester.tap(finish);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  for (final keyboard in [false, true]) {
    testWidgets(
      'recording name commits after dialog exit; keyboard=$keyboard',
      (tester) async {
        final fixture = await mount(tester);
        await showName(tester);
        // TextField is present in both the legacy and the new TextFormField.
        await tester.enterText(find.byType(TextField), '  Evening walk  ');
        if (keyboard) {
          await tester.testTextInput.receiveAction(TextInputAction.done);
        } else {
          await tester.tap(find.widgetWithText(FilledButton, strings.save));
        }
        // The pop Future resolves before the dialog's reverse transition.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(fixture.savedNames, ['Evening walk']);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text(strings.activitySaved), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('cancel recording name never saves or disposes live editor', (
    tester,
  ) async {
    final fixture = await mount(tester);
    await showName(tester);
    await tester.enterText(find.byType(TextField), 'Unsaved name');
    await tester.tap(find.widgetWithText(TextButton, strings.cancel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(fixture.savedNames, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
    await showName(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, strings.cancel));
    await tester.pumpAndSettle();
    expect(fixture.savedNames, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
