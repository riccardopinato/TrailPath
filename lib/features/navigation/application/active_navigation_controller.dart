import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trail_path/core/domain/battery_policy.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/services/service_contracts.dart';
import 'package:trail_path/core/services/service_providers.dart';
import 'package:trail_path/features/outdoor/application/battery_mode_controller.dart';

final activeNavigationProvider =
    NotifierProvider<ActiveNavigationController, ActiveNavigationState>(
      ActiveNavigationController.new,
    );

class ActiveNavigationState {
  const ActiveNavigationState({
    this.route,
    this.event,
    this.isActive = false,
    this.error,
  });

  final RoutePlan? route;
  final NavigationEvent? event;
  final bool isActive;
  final String? error;

  ActiveNavigationState copyWith({
    RoutePlan? route,
    NavigationEvent? event,
    bool? isActive,
    String? error,
    bool clearError = false,
  }) {
    return ActiveNavigationState(
      route: route ?? this.route,
      event: event ?? this.event,
      isActive: isActive ?? this.isActive,
      error: clearError ? null : error ?? this.error,
    );
  }
}

class ActiveNavigationController extends Notifier<ActiveNavigationState> {
  StreamSubscription<NavigationEvent>? _subscription;
  NavigationEngine? _engine;
  NavigationFeedback? _feedback;
  int _request = 0;
  Future<void> _feedbackChain = Future<void>.value();

  bool _isCurrent(int request) => ref.mounted && request == _request;

  Future<void> _queueFeedback(Future<void> Function() action) {
    final next = _feedbackChain.then((_) async {
      try {
        await action();
      } on Object {
        // Voice feedback is optional, including configuration and shutdown.
      }
    });
    _feedbackChain = next;
    return next;
  }

  @override
  ActiveNavigationState build() {
    ref.listen(batteryModeProvider, (previous, next) {
      next.whenData((mode) {
        if (state.isActive) {
          unawaited(_applyBatteryMode(mode));
        }
      });
    });
    ref.onDispose(() {
      _request++;
      final subscription = _subscription;
      _subscription = null;
      unawaited(subscription?.cancel() ?? Future<void>.value());

      final engine = _engine;
      if (engine != null) {
        unawaited(engine.stop());
      }

      final feedback = _feedback;
      if (feedback != null) {
        unawaited(_queueFeedback(feedback.stop));
      }
    });
    return const ActiveNavigationState();
  }

  Future<void> _applyBatteryMode(BatteryMode mode) async {
    try {
      final engine = _engine;
      if (engine != null) {
        await engine.setBatteryMode(mode);
      }
    } on Object {
      // Keep navigation alive if a platform stream cannot be reconfigured
      // while the activity is running.
    }
  }

  Future<void> start(RoutePlan route, String languageCode) async {
    final request = ++_request;
    await _subscription?.cancel();
    if (!_isCurrent(request)) {
      return;
    }
    state = ActiveNavigationState(route: route);

    try {
      final feedback = ref.read(navigationFeedbackProvider);
      _feedback = feedback;
      await _queueFeedback(() async {
        if (_isCurrent(request)) {
          await feedback.configure(languageCode);
        }
      });
      final voice = _voiceMessages(languageCode);

      if (!_isCurrent(request)) {
        return;
      }

      final engine = ref.read(navigationEngineProvider);
      _engine = engine;
      _subscription = engine.events.listen(
        (event) {
          if (!_isCurrent(request)) {
            return;
          }
          state = state.copyWith(
            event: event,
            isActive: event.type != NavigationEventType.stopped,
            clearError: true,
          );

          switch (event.type) {
            case NavigationEventType.offRoute:
              unawaited(
                _queueFeedback(() async {
                  if (!_isCurrent(request) || !state.isActive) return;
                  await _safeAlert(feedback);
                  if (_isCurrent(request) && state.isActive) {
                    await _safeSpeak(feedback, voice.offRoute);
                  }
                }),
              );
            case NavigationEventType.backOnRoute:
              unawaited(
                _queueFeedback(() async {
                  if (_isCurrent(request) && state.isActive) {
                    await _safeSpeak(feedback, voice.backOnRoute);
                  }
                }),
              );
            case NavigationEventType.arrived:
              unawaited(
                _queueFeedback(() async {
                  if (!_isCurrent(request) || !state.isActive) return;
                  await _safeAlert(feedback);
                  if (_isCurrent(request) && state.isActive) {
                    await _safeSpeak(feedback, voice.arrived);
                  }
                }),
              );
            case NavigationEventType.started:
            case NavigationEventType.instruction:
            case NavigationEventType.stopped:
              break;
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!_isCurrent(request)) {
            return;
          }
          state = state.copyWith(error: error.toString());
        },
      );

      final batteryMode = await ref.read(batteryModeProvider.future);
      if (!_isCurrent(request)) {
        return;
      }
      await engine.start(route, mode: batteryMode);
      if (!_isCurrent(request)) {
        return;
      }
      // A stream can finish before start() returns. Do not overwrite its
      // terminal stopped event (or an already delivered error).
      if (state.event?.type != NavigationEventType.stopped) {
        state = state.copyWith(isActive: true);
      }
    } on Object catch (error) {
      if (_isCurrent(request)) {
        state = state.copyWith(isActive: false, error: error.toString());
      }
    }
  }

  Future<void> stop() async {
    final request = ++_request;
    final engine = _engine;
    final feedback = _feedback;
    final subscription = _subscription;
    _subscription = null;

    // Enqueue voice cleanup before a replacement configures the same
    // feedback provider; GPS stop itself is never delayed by voice cleanup.
    final feedbackStop = feedback == null
        ? Future<void>.value()
        : _queueFeedback(feedback.stop);
    try {
      if (engine != null) {
        await engine.stop();
      }
    } finally {
      await subscription?.cancel();
      if (_isCurrent(request)) {
        state = state.copyWith(isActive: false);
      }
    }
    await feedbackStop;
  }
}

Future<void> _safeSpeak(NavigationFeedback feedback, String message) async {
  try {
    await feedback.speak(message);
  } on Object {
    // Voice guidance is best-effort.
  }
}

Future<void> _safeAlert(NavigationFeedback feedback) async {
  try {
    await feedback.alert();
  } on Object {
    // Haptics are best-effort.
  }
}

({String offRoute, String backOnRoute, String arrived}) _voiceMessages(
  String languageCode,
) {
  return switch (languageCode) {
    'it' => (
      offRoute: 'Fuori percorso',
      backOnRoute: 'Sei tornato sul percorso',
      arrived: 'Sei arrivato',
    ),
    'es' => (
      offRoute: 'Fuera de ruta',
      backOnRoute: 'Has vuelto a la ruta',
      arrived: 'Has llegado',
    ),
    'fr' => (
      offRoute: 'Hors parcours',
      backOnRoute: 'Vous êtes revenu sur le parcours',
      arrived: 'Vous êtes arrivé',
    ),
    'pt' => (
      offRoute: 'Fora do percurso',
      backOnRoute: 'Regressou ao percurso',
      arrived: 'Chegou ao destino',
    ),
    _ => (
      offRoute: 'Off route',
      backOnRoute: 'You are back on route',
      arrived: 'You have arrived',
    ),
  };
}
