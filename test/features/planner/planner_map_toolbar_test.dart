import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/features/planner/presentation/planner_map_toolbar.dart';

void main() {
  testWidgets('all map controls fit 320dp at 150 percent text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: Material(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 288, // 320dp less the screen's 16dp side paddings.
                child: PlannerMapToolbar(
                  brand: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 13),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.terrain, size: 20),
                        SizedBox(width: 8),
                        Text('TrailPath'),
                      ],
                    ),
                  ),
                  actions: [
                    for (var index = 0; index < 4; index++)
                      SizedBox(key: ValueKey(index), width: 48, height: 48),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final bounds = tester.getRect(find.byType(PlannerMapToolbar));
    for (var index = 0; index < 4; index++) {
      final control = tester.getRect(find.byKey(ValueKey(index)));
      expect(control.left, greaterThanOrEqualTo(bounds.left));
      expect(control.right, lessThanOrEqualTo(bounds.right));
      expect(control.size, const Size(48, 48));
    }
  });
}
