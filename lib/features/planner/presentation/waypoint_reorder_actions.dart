import 'package:flutter/material.dart';
import 'package:trail_path/core/localization/app_localizations.dart';

/// Shared native/Web controls for an explicit adjacent waypoint move.
class WaypointReorderActions extends StatelessWidget {
  const WaypointReorderActions({
    required this.strings,
    required this.onMoveEarlier,
    required this.onMoveLater,
    super.key,
  });

  final AppLocalizations strings;
  final VoidCallback? onMoveEarlier;
  final VoidCallback? onMoveLater;

  @override
  Widget build(BuildContext context) {
    if (onMoveEarlier == null && onMoveLater == null) {
      return const SizedBox.shrink();
    }
    return Wrap(
      alignment: WrapAlignment.end,
      children: [
        IconButton(
          tooltip: strings.moveWaypointEarlier,
          onPressed: onMoveEarlier,
          icon: const Icon(Icons.arrow_upward_rounded),
        ),
        IconButton(
          tooltip: strings.moveWaypointLater,
          onPressed: onMoveLater,
          icon: const Icon(Icons.arrow_downward_rounded),
        ),
      ],
    );
  }
}
