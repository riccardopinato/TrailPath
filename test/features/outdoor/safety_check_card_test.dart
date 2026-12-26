import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trail_path/core/domain/models.dart';
import 'package:trail_path/core/localization/app_localizations.dart';
import 'package:trail_path/features/outdoor/presentation/outdoor_screen.dart';

// Expected copy is literal, rather than calling the presentation code for its
// own assertions. Prefix labels are the existing localized product terms.
const _copy = <String, List<String>>{
  'it': [
    'Attivi',
    'Disattivati',
    'Non verificato',
    'Almeno una regione scaricata; copertura del percorso non verificata',
    'Nessuna regione completa; copertura non verificata',
    'Scaricamento e copertura non verificati',
    'Attivo (può limitare il GPS)',
    'Disattivato',
    'Consentito durante l’uso dell’app',
    'Ultima verifica: {a} da controllare · {u} non verificati',
  ],
  'en': [
    'Enabled',
    'Disabled',
    'Not verified',
    'At least one region downloaded; route coverage not verified',
    'No complete region; coverage not verified',
    'Download and coverage not verified',
    'On (may limit GPS)',
    'Off',
    'Granted while using the app',
    'Last check: {a} to review · {u} not verified',
  ],
  'es': [
    'Activos',
    'Desactivados',
    'No verificado',
    'Al menos una región descargada; cobertura de la ruta no verificada',
    'Ninguna región completa; cobertura no verificada',
    'Descarga y cobertura no verificadas',
    'Activo (puede limitar el GPS)',
    'Desactivado',
    'Permitido mientras se usa la aplicación',
    'Última comprobación: {a} por revisar · {u} sin verificar',
  ],
  'fr': [
    'Activés',
    'Désactivés',
    'Non vérifié',
    'Au moins une région téléchargée ; couverture du parcours non vérifiée',
    'Aucune région complète ; couverture non vérifiée',
    'Téléchargement et couverture non vérifiés',
    'Activé (peut limiter le GPS)',
    'Désactivé',
    'Autorisé pendant l’utilisation de l’application',
    'Dernière vérification : {a} à contrôler · {u} non vérifiés',
  ],
  'pt': [
    'Ativos',
    'Desativados',
    'Não verificado',
    'Pelo menos uma região descarregada; cobertura do trajeto não verificada',
    'Nenhuma região completa; cobertura não verificada',
    'Transferência e cobertura não verificadas',
    'Ativo (pode limitar o GPS)',
    'Desativado',
    'Permitido durante a utilização da aplicação',
    'Última verificação: {a} a verificar · {u} não verificados',
  ],
};

const _positive = SafetySnapshot(
  batteryPercent: 20,
  hasLocationPermission: true,
  locationServiceEnabled: true,
  isOfflineMapAvailable: true, // A region exists somewhere, not coverage proof.
  isPowerSaveMode: false,
  locationPermission: PermissionHealth.granted,
  notificationPermission: PermissionHealth.granted,
);
const _negative = SafetySnapshot(
  batteryPercent: 19,
  hasLocationPermission: false,
  locationServiceEnabled: false,
  isOfflineMapAvailable: false,
  isPowerSaveMode: true,
  locationPermission: PermissionHealth.denied,
  notificationPermission: PermissionHealth.restricted,
);
const _unknown = SafetySnapshot(
  batteryPercent: -1,
  hasLocationPermission: false,
  locationServiceEnabled: null,
  isOfflineMapAvailable: null,
  isPowerSaveMode: null,
  locationPermission: PermissionHealth.unsupported,
  notificationPermission: PermissionHealth.unknown,
);
const _mixed = SafetySnapshot(
  batteryPercent: 20,
  hasLocationPermission: true,
  locationServiceEnabled: false,
  isOfflineMapAvailable: true,
  isPowerSaveMode: null,
  locationPermission: PermissionHealth.granted,
  notificationPermission: PermissionHealth.permanentlyDenied,
);

void main() {
  for (final entry in _copy.entries) {
    testWidgets('${entry.key}: safety chips state, semantics and uncertainty', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 1300);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final strings = AppLocalizations(Locale(entry.key));
        final copy = entry.value;
        var actionCalls = 0;

        Future<void> show(SafetySnapshot data, Brightness brightness) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: SafetyCheckCard(
                    strings: strings,
                    snapshot: data,
                    loading: false,
                    error: null,
                    onRefresh: () => actionCalls++,
                    onAppSettings: () => actionCalls++,
                    onLocationSettings: () => actionCalls++,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        void label(String prefix, String state, String key, IconData icon) {
          final full = '$prefix: $state';
          expect(find.text(full), findsOneWidget);
          expect(find.bySemanticsLabel(full), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byIcon(icon),
            ),
            findsOneWidget,
          );
        }

        void summary(int attention, int uncertain) {
          final summaryText = copy[9]
              .replaceAll('{a}', '$attention')
              .replaceAll('{u}', '$uncertain');
          expect(find.text(summaryText), findsOneWidget);
          final summaryY = tester
              .getTopLeft(
                find.byKey(const ValueKey('safety-observation-summary')),
              )
              .dy;
          final disclaimerY = tester
              .getTopLeft(find.byKey(const ValueKey('safety-disclaimer')))
              .dy;
          final firstChipY = tester
              .getTopLeft(find.byKey(const ValueKey('safety-battery')))
              .dy;
          expect(find.text(strings.safetyForegroundHint), findsOneWidget);
          expect(summaryY, lessThan(disclaimerY));
          expect(disclaimerY, lessThan(firstChipY));
          // Presentation must not trigger settings actions or refresh on its own.
          expect(actionCalls, 0);
        }

        const ok = Icons.check_circle_outline_rounded;
        const attention = Icons.error_outline_rounded;
        const warning = Icons.warning_amber_rounded;
        const unknown = Icons.help_outline_rounded;

        await show(_positive, Brightness.light);
        label(
          strings.locationServices,
          copy[0],
          'safety-location-services',
          ok,
        );
        label(strings.offlineMap, copy[3], 'safety-offline', unknown);
        label(strings.systemBatterySaver, copy[7], 'safety-power-save', ok);
        label(strings.gpsPermission, copy[8], 'safety-gps-permission', ok);
        // Even if all other readings are positive, downloaded offline maps do
        // not prove geographic coverage; the summary is never all clear.
        summary(0, 1);

        await show(_negative, Brightness.dark);
        label(
          strings.locationServices,
          copy[1],
          'safety-location-services',
          attention,
        );
        label(strings.offlineMap, copy[4], 'safety-offline', attention);
        label(
          strings.systemBatterySaver,
          copy[6],
          'safety-power-save',
          warning,
        );
        label(
          strings.gpsPermission,
          strings.safetyDenied,
          'safety-gps-permission',
          attention,
        );
        label(
          strings.safetyNotifications,
          strings.safetyRestricted,
          'safety-notifications',
          attention,
        );
        summary(6, 0);

        await show(_unknown, Brightness.light);
        label(
          strings.locationServices,
          copy[2],
          'safety-location-services',
          unknown,
        );
        label(strings.offlineMap, copy[5], 'safety-offline', unknown);
        label(
          strings.systemBatterySaver,
          copy[2],
          'safety-power-save',
          unknown,
        );
        label(
          strings.gpsPermission,
          strings.safetyUnsupported,
          'safety-gps-permission',
          unknown,
        );
        label(
          strings.safetyNotifications,
          strings.safetyUnknown,
          'safety-notifications',
          unknown,
        );
        summary(0, 6);

        await show(_mixed, Brightness.dark);
        label(strings.offlineMap, copy[3], 'safety-offline', unknown);
        label(
          strings.safetyNotifications,
          strings.safetyPermanentlyDenied,
          'safety-notifications',
          attention,
        );
        summary(2, 2);

        // In one locale exercise the Cartesian product as well; above, every
        // locale independently covers each state of every boolean chip.
        if (entry.key == 'en') {
          for (final service in <bool?>[true, false, null]) {
            for (final offline in <bool?>[true, false, null]) {
              for (final saver in <bool?>[true, false, null]) {
                await show(
                  SafetySnapshot(
                    batteryPercent: 20,
                    hasLocationPermission: true,
                    locationServiceEnabled: service,
                    isOfflineMapAvailable: offline,
                    isPowerSaveMode: saver,
                    locationPermission: PermissionHealth.granted,
                    notificationPermission: PermissionHealth.granted,
                  ),
                  Brightness.light,
                );
                label(
                  strings.locationServices,
                  service == null
                      ? copy[2]
                      : service
                      ? copy[0]
                      : copy[1],
                  'safety-location-services',
                  service == null
                      ? unknown
                      : service
                      ? ok
                      : attention,
                );
                label(
                  strings.offlineMap,
                  offline == null
                      ? copy[5]
                      : offline
                      ? copy[3]
                      : copy[4],
                  'safety-offline',
                  offline == false ? attention : unknown,
                );
                label(
                  strings.systemBatterySaver,
                  saver == null
                      ? copy[2]
                      : saver
                      ? copy[6]
                      : copy[7],
                  'safety-power-save',
                  saver == null
                      ? unknown
                      : saver
                      ? warning
                      : ok,
                );
                summary(
                  (service == false ? 1 : 0) +
                      (offline == false ? 1 : 0) +
                      (saver == true ? 1 : 0),
                  (service == null ? 1 : 0) +
                      (offline != false ? 1 : 0) +
                      (saver == null ? 1 : 0),
                );
              }
            }
          }
        }
      } finally {
        semantics.dispose();
      }
    });
  }
}
