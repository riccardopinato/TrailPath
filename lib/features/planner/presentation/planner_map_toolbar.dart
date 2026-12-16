import 'package:flutter/material.dart';

/// The map header stays independent from the map platform view.
class PlannerMapToolbar extends StatelessWidget {
  const PlannerMapToolbar({
    required this.brand,
    required this.actions,
    super.key,
  });

  final Widget brand;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          brand,
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    );
  }
}
