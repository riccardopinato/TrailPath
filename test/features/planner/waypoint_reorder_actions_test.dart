import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/localization/app_localizations.dart';
import 'package:trail_path/features/planner/presentation/waypoint_reorder_actions.dart';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets(
      'adjacent moves use localized tooltips for ${locale.languageCode}',
      (tester) async {
        final strings = AppLocalizations(locale);
        var moves = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 96,
                  child: WaypointReorderActions(
                    strings: strings,
                    onMoveEarlier: null,
                    onMoveLater: () => moves++,
                  ),
                ),
              ),
            ),
          ),
        );
        final earlier = find.byTooltip(strings.moveWaypointEarlier);
        final later = find.byTooltip(strings.moveWaypointLater);
        expect(earlier, findsOneWidget);
        expect(later, findsOneWidget);
        final earlierButton = find.byWidgetPredicate(
          (widget) =>
              widget is IconButton &&
              widget.tooltip == strings.moveWaypointEarlier,
        );
        final laterButton = find.byWidgetPredicate(
          (widget) =>
              widget is IconButton &&
              widget.tooltip == strings.moveWaypointLater,
        );
        expect(earlierButton, findsOneWidget);
        expect(laterButton, findsOneWidget);
        expect(tester.widget<IconButton>(earlierButton).onPressed, isNull);
        expect(tester.widget<IconButton>(laterButton).onPressed, isNotNull);
        await tester.tap(laterButton);
        expect(moves, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('no adjacent move hides the controls', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WaypointReorderActions(
            strings: const AppLocalizations(Locale('it')),
            onMoveEarlier: null,
            onMoveLater: null,
          ),
        ),
      ),
    );
    expect(find.byType(IconButton), findsNothing);
  });
}
