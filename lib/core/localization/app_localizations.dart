import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<Locale> supportedLocales = [
    Locale('it'),
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('pt'),
  ];

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('it'));
  }

  String _value(String key) {
    final language = _values.containsKey(locale.languageCode)
        ? locale.languageCode
        : 'en';
    return _values[language]?[key] ?? _values['en']?[key] ?? key;
  }

  String get planner => _value('planner');
  String get record => _value('record');
  String get routes => _value('routes');
  String get searchPlace => _value('searchPlace');
  String get noSearchResults => _value('noSearchResults');
  String get searchFailed => _value('searchFailed');
  String get createRoute => _value('createRoute');
  String get tapMapHint => _value('tapMapHint');
  String get distance => _value('distance');
  String get ascent => _value('ascent');
  String get duration => _value('duration');
  String get readyToRecord => _value('readyToRecord');
  String get startRecording => _value('startRecording');
  String get yourRoutes => _value('yourRoutes');
  String get noRoutes => _value('noRoutes');
  String get noRoutesHint => _value('noRoutesHint');
  String get foundationReady => _value('foundationReady');
  String get mapLayers => _value('mapLayers');
  String get centerLocation => _value('centerLocation');
  String get locationServiceOff => _value('locationServiceOff');
  String get locationUnavailable => _value('locationUnavailable');
  String get locationPermissionNeeded => _value('locationPermissionNeeded');
  String get locationReady => _value('locationReady');
  String get locationWaiting => _value('locationWaiting');
  String get tapMapContinue => _value('tapMapContinue');
  String get pointsShort => _value('pointsShort');
  String get waypoints => _value('waypoints');
  String get undo => _value('undo');
  String get redo => _value('redo');
  String get clear => _value('clear');
  String get saveRoute => _value('saveRoute');
  String get save => _value('save');
  String get cancel => _value('cancel');
  String get route => _value('route');
  String get routeName => _value('routeName');
  String get routeSaved => _value('routeSaved');
  String get routeSavedDraftRetained => _value('routeSavedDraftRetained');
  String get routeSaveFailed => _value('routeSaveFailed');
  String get profileHiking => _value('profileHiking');
  String get profileTrailRun => _value('profileTrailRun');
  String get profileWalking => _value('profileWalking');
  String get profileMtb => _value('profileMtb');
  String get profileCycling => _value('profileCycling');
  String get profileDogWalk => _value('profileDogWalk');
  String get delete => _value('delete');
  String get deleteRoute => _value('deleteRoute');
  String get routingReady => _value('routingReady');
  String get routingCalculating => _value('routingCalculating');
  String get routeSnapped => _value('routeSnapped');
  String get routeUnavailable => _value('routeUnavailable');
  String get routeLocalFallback => _value('routeLocalFallback');
  String get routeEditHint => _value('routeEditHint');
  String get routeEditActive => _value('routeEditActive');
  String get routeDragActive => _value('routeDragActive');
  String get traceMode => _value('traceMode');
  String get traceHint => _value('traceHint');
  String get traceDrawing => _value('traceDrawing');
  String get traceProcessing => _value('traceProcessing');
  String get traceTooShort => _value('traceTooShort');
  String get traceFailed => _value('traceFailed');
  String get routePressTooFar => _value('routePressTooFar');
  String get waypointSelected => _value('waypointSelected');
  String get removeWaypoint => _value('removeWaypoint');
  String get moveWaypointEarlier => _value('moveWaypointEarlier');
  String get moveWaypointLater => _value('moveWaypointLater');
  String get elevationProfile => _value('elevationProfile');
  String get showElevationOnMap => _value('showElevationOnMap');
  String get elevation => _value('elevation');
  String get descent => _value('descent');
  String get grade => _value('grade');
  String get elevationLoading => _value('elevationLoading');
  String get elevationUnavailable => _value('elevationUnavailable');
  String get importGpx => _value('importGpx');
  String get shareGpx => _value('shareGpx');
  String get gpxImported => _value('gpxImported');
  String get gpxImportError => _value('gpxImportError');
  String get gpxExportError => _value('gpxExportError');
  String get recording => _value('recording');
  String get paused => _value('paused');
  String get pause => _value('pause');
  String get resume => _value('resume');
  String get finish => _value('finish');
  String get discard => _value('discard');
  String get recoveredRecording => _value('recoveredRecording');
  String get recoveredRecordingHint => _value('recoveredRecordingHint');
  String get activityName => _value('activityName');
  String get activitySaved => _value('activitySaved');
  String get activityTooShort => _value('activityTooShort');
  String get currentPace => _value('currentPace');
  String get gpsAccuracy => _value('gpsAccuracy');
  String get backgroundRecording => _value('backgroundRecording');
  String get yourActivities => _value('yourActivities');
  String get noActivities => _value('noActivities');
  String get noActivitiesHint => _value('noActivitiesHint');
  String get deleteActivity => _value('deleteActivity');
  String get navigate => _value('navigate');
  String get navigationActive => _value('navigationActive');
  String get offRoute => _value('offRoute');
  String get backOnRoute => _value('backOnRoute');
  String get arrived => _value('arrived');
  String get remainingDistance => _value('remainingDistance');
  String get routeProgress => _value('routeProgress');
  String get distanceFromRoute => _value('distanceFromRoute');
  String get backToRouteHint => _value('backToRouteHint');
  String get offline => _value('offline');
  String get offlineMaps => _value('offlineMaps');
  String get offlineHint => _value('offlineHint');
  String get downloadOffline => _value('downloadOffline');
  String get downloadingOffline => _value('downloadingOffline');
  String get offlineReady => _value('offlineReady');
  String get offlineFailed => _value('offlineFailed');
  String get offlineStorage => _value('offlineStorage');
  String get clearMapCache => _value('clearMapCache');
  String get cacheCleared => _value('cacheCleared');
  String get deleteOfflineMap => _value('deleteOfflineMap');
  String get noOfflineMaps => _value('noOfflineMaps');
  String get noOfflineMapsHint => _value('noOfflineMapsHint');
  String get storageUsed => _value('storageUsed');
  String get outdoor => _value('outdoor');
  String get outdoorHint => _value('outdoorHint');
  String get batteryMode => _value('batteryMode');
  String get batteryPerformance => _value('batteryPerformance');
  String get batteryBalanced => _value('batteryBalanced');
  String get batterySaver => _value('batterySaver');
  String get batteryPerformanceHint => _value('batteryPerformanceHint');
  String get batteryBalancedHint => _value('batteryBalancedHint');
  String get batterySaverHint => _value('batterySaverHint');
  String get backToCar => _value('backToCar');
  String get backToCarHint => _value('backToCarHint');
  String get saveCarHere => _value('saveCarHere');
  String get updateCarPosition => _value('updateCarPosition');
  String get carPositionSaved => _value('carPositionSaved');
  String get carSavedAt => _value('carSavedAt');
  String get openBackToCar => _value('openBackToCar');
  String get clearCar => _value('clearCar');
  String get clearCarHint => _value('clearCarHint');
  String get safetyCheck => _value('safetyCheck');
  String get safetyCheckHint => _value('safetyCheckHint');
  String get refresh => _value('refresh');
  String get battery => _value('battery');
  String get systemBatterySaver => _value('systemBatterySaver');
  String get gpsPermission => _value('gpsPermission');
  String get safetyLocationOn => _value('safetyLocationOn');
  String get safetyLocationOff => _value('safetyLocationOff');
  String get safetyOfflineDownloaded => _value('safetyOfflineDownloaded');
  String get safetyOfflineNone => _value('safetyOfflineNone');
  String get safetyOfflineUnknown => _value('safetyOfflineUnknown');
  String get safetySaverOn => _value('safetySaverOn');
  String get safetySaverOff => _value('safetySaverOff');
  String get safetyGrantedForeground => _value('safetyGrantedForeground');
  String safetyObservationSummary(int attention, int uncertain) =>
      _value('safetyObservationSummary')
          .replaceAll('{attention}', '$attention')
          .replaceAll('{uncertain}', '$uncertain');
  String get safetyGranted => _value('safetyGranted');
  String get safetyDenied => _value('safetyDenied');
  String get safetyPermanentlyDenied => _value('safetyPermanentlyDenied');
  String get safetyRestricted => _value('safetyRestricted');
  String get safetyUnknown => _value('safetyUnknown');
  String get safetyUnsupported => _value('safetyUnsupported');
  String get safetyNotifications => _value('safetyNotifications');
  String get safetyForegroundHint => _value('safetyForegroundHint');
  String get safetyAppSettings => _value('safetyAppSettings');
  String get safetyLocationSettings => _value('safetyLocationSettings');
  String get safetySettingsUnavailable => _value('safetySettingsUnavailable');
  String get locationServices => _value('locationServices');
  String get offlineMap => _value('offlineMap');
  String get sharePosition => _value('sharePosition');
  String get sharePositionHint => _value('sharePositionHint');
  String get sharedPositionMessage => _value('sharedPositionMessage');
  String get sharePositionError => _value('sharePositionError');
  String get distanceToCar => _value('distanceToCar');
  String get direction => _value('direction');
  String get waitingForGps => _value('waitingForGps');
  String get gpsEvery => _value('gpsEvery');

  String get onboardingTitle => _value('onboardingTitle');
  String get onboardingIntro => _value('onboardingIntro');
  String get onboardingPlanTitle => _value('onboardingPlanTitle');
  String get onboardingPlanBody => _value('onboardingPlanBody');
  String get onboardingOfflineTitle => _value('onboardingOfflineTitle');
  String get onboardingOfflineBody => _value('onboardingOfflineBody');
  String get onboardingRecordTitle => _value('onboardingRecordTitle');
  String get onboardingRecordBody => _value('onboardingRecordBody');
  String get onboardingPrivacy => _value('onboardingPrivacy');
  String get onboardingStart => _value('onboardingStart');

  static const Map<String, Map<String, String>> _values = {
    'it': {
      'safetyLocationOn': 'Attivi',
      'safetyLocationOff': 'Disattivati',
      'safetyOfflineDownloaded':
          'Almeno una regione scaricata; copertura del percorso non verificata',
      'safetyOfflineNone': 'Nessuna regione completa; copertura non verificata',
      'safetyOfflineUnknown': 'Scaricamento e copertura non verificati',
      'safetySaverOn': 'Attivo (può limitare il GPS)',
      'safetySaverOff': 'Disattivato',
      'safetyGrantedForeground': 'Consentito durante l’uso dell’app',
      'safetyObservationSummary': 'Ultima verifica: {attention} da controllare · {uncertain} non verificati',
      'safetyGranted': 'Consentito',
      'safetyDenied': 'Negato',
      'safetyPermanentlyDenied': 'Negato permanentemente',
      'safetyRestricted': 'Limitato',
      'safetyUnknown': 'Non verificato',
      'safetyUnsupported': 'Non supportato',
      'safetyNotifications': 'Notifiche',
      'safetyForegroundHint': 'Questi controlli descrivono le impostazioni, non garantiscono la registrazione in background. Verifica le restrizioni batteria del dispositivo e prova il GPS prima di partire.',
      'safetyAppSettings': 'Impostazioni app',
      'safetyLocationSettings': 'Impostazioni posizione',
      'safetySettingsUnavailable': 'Impostazioni non disponibili',
      'onboardingTitle': 'Prima di partire',
      'onboardingIntro': 'TrailPath ti aiuta a pianificare percorsi outdoor e, con il GPS disponibile, a registrare e seguire percorsi salvati anche senza rete.',
      'onboardingPlanTitle': 'Pianifica su sentieri e strade',
      'onboardingPlanBody': 'Tocca la mappa, cerca un luogo o disegna la traccia. Il percorso viene agganciato alla rete OSM quando disponibile.',
      'onboardingOfflineTitle': 'Prepara la mappa offline',
      'onboardingOfflineBody': 'Scarica la zona del percorso prima di uscire e verifica che il download sia completo e la copertura adeguata. Le zone non scaricate potrebbero non essere visibili senza rete.',
      'onboardingRecordTitle': 'Registra e naviga',
      'onboardingRecordBody': 'Usa il GPS per registrare l’attività, seguire percorsi salvati e ritrovare il punto auto.',
      'onboardingPrivacy': 'Percorsi salvati e attività registrate sono memorizzati sul dispositivo. Le funzioni online comunicano ai servizi esterni le zone richieste per la mappa, i testi di ricerca o le coordinate del percorso, anche per le quote. La posizione serve alle funzioni GPS; puoi scegliere di condividere file GPX o la tua posizione.',
      'onboardingStart': 'Inizia con TrailPath',
      'planner': 'Pianifica',
      'record': 'Registra',
      'routes': 'Percorsi',
      'searchPlace': 'Cerca luogo o sentiero',
      'noSearchResults': 'Nessun risultato trovato',
      'searchFailed': 'Ricerca non disponibile. Riprova più tardi',
      'createRoute': 'Crea un percorso',
      'tapMapHint': 'Tocca la mappa per aggiungere il primo punto',
      'distance': 'Distanza',
      'ascent': 'Salita',
      'duration': 'Tempo',
      'readyToRecord': 'Pronto a registrare',
      'startRecording': 'Avvia registrazione',
      'yourRoutes': 'I tuoi percorsi',
      'noRoutes': 'Nessun percorso salvato',
      'noRoutesHint': 'I percorsi pianificati compariranno qui.',
      'foundationReady': 'Mappa e posizione attive',
      'mapLayers': 'Livelli mappa',
      'centerLocation': 'Centra sulla mia posizione',
      'locationServiceOff': 'Attiva i servizi di localizzazione',
      'locationUnavailable': 'Posizione temporaneamente non disponibile',
      'locationPermissionNeeded': 'Consenti l’accesso alla posizione',
      'locationReady': 'GPS attivo',
      'locationWaiting': 'In attesa della posizione',
      'tapMapContinue': 'Tocca la mappa per aggiungere altri punti',
      'pointsShort': 'pt',
      'waypoints': 'Punti',
      'undo': 'Annulla',
      'redo': 'Ripristina',
      'clear': 'Pulisci',
      'saveRoute': 'Salva percorso',
      'save': 'Salva',
      'cancel': 'Annulla',
      'route': 'Percorso',
      'routeName': 'Nome percorso',
      'routeSaved': 'Percorso salvato',
      'routeSavedDraftRetained':
          'Percorso salvato. Il percorso corrente non è stato cancellato.',
      'routeSaveFailed': 'Salvataggio non riuscito. Riprova.',
      'profileHiking': 'Trekking',
      'profileTrailRun': 'Trail run',
      'profileWalking': 'Passeggiata',
      'profileMtb': 'MTB',
      'profileCycling': 'Bici',
      'profileDogWalk': 'Cane',
      'delete': 'Elimina',
      'deleteRoute': 'Eliminare il percorso?',
      'routingReady': 'Routing pronto',
      'routingCalculating': 'Calcolo percorso su sentieri e strade…',
      'routeSnapped': 'Percorso agganciato alla rete OSM',
      'routeUnavailable': 'Routing non disponibile: modifica i punti o riprova',
      'routeLocalFallback': 'Percorso locale o GPX non agganciato alla rete',
      'routeEditHint':
          'Tocca la linea per modificarla; trascina i punti per spostarli.',
      'routeEditActive': 'Modifica attiva: trascina i punti bianchi tra le tappe per inserirne di nuovi.',
      'routeDragActive': 'Spostamento in corso: rilascia per ricalcolare solo il tratto modificato.',
      'traceMode': 'Disegna percorso',
      'traceHint': 'Modalità Disegna: trascina il dito sulla mappa per seguire il sentiero desiderato.',
      'traceDrawing': 'Continua a disegnare; al rilascio TrailPath aggancerà il tratto alla rete OSM.',
      'traceProcessing': 'Conversione del gesto in percorso reale…',
      'traceTooShort': 'Disegna un tratto un po’ più lungo.',
      'traceFailed': 'Impossibile convertire il gesto in un percorso.',
      'routePressTooFar': 'Tieni premuto più vicino alla linea del percorso.',
      'waypointSelected': 'Punto selezionato',
      'removeWaypoint': 'Rimuovi',
      'moveWaypointEarlier': 'Sposta tappa prima',
      'moveWaypointLater': 'Sposta tappa dopo',
      'elevationProfile': 'Profilo altimetrico',
      'showElevationOnMap': 'Mostra il punto sulla mappa',
      'elevation': 'Quota',
      'descent': 'Discesa',
      'grade': 'Pendenza',
      'elevationLoading': 'Calcolo quota e dislivello…',
      'elevationUnavailable': 'Profilo altimetrico non disponibile',
      'importGpx': 'Importa GPX',
      'shareGpx': 'Condividi GPX',
      'gpxImported': 'GPX importato',
      'gpxImportError': 'Impossibile importare questo GPX',
      'gpxExportError': 'Impossibile esportare il GPX',
      'recording': 'Registrazione in corso',
      'paused': 'Registrazione in pausa',
      'pause': 'Pausa',
      'resume': 'Riprendi',
      'finish': 'Termina',
      'discard': 'Scarta',
      'recoveredRecording': 'Registrazione recuperata',
      'recoveredRecordingHint': 'Ho trovato una registrazione interrotta. Puoi riprenderla o scartarla.',
      'activityName': 'Nome attività',
      'activitySaved': 'Attività salvata',
      'activityTooShort': 'Traccia troppo breve per essere salvata',
      'currentPace': 'Passo',
      'gpsAccuracy': 'Precisione GPS',
      'backgroundRecording': 'Registrazione GPS anche in background',
      'yourActivities': 'Le tue attività',
      'noActivities': 'Nessuna attività registrata',
      'noActivitiesHint': 'Le attività completate compariranno qui.',
      'deleteActivity': 'Eliminare l’attività?',
      'navigate': 'Naviga',
      'navigationActive': 'Navigazione attiva',
      'offRoute': 'Fuori percorso',
      'backOnRoute': 'Tornato sul percorso',
      'arrived': 'Arrivato',
      'remainingDistance': 'Rimanente',
      'routeProgress': 'Progresso',
      'distanceFromRoute': 'Dalla traccia',
      'backToRouteHint':
          'Rientra verso la linea del percorso indicata sulla mappa.',
      'offline': 'Offline',
      'offlineMaps': 'Mappe offline',
      'offlineHint': 'Scarica la zona di un percorso salvato e verifica la copertura prima di partire. Se il GPS è disponibile, la navigazione su percorsi salvati può funzionare offline; ricerca online, calcolo dei percorsi e delle quote richiedono rete.',
      'downloadOffline': 'Scarica mappa',
      'downloadingOffline': 'Download mappa…',
      'offlineReady': 'Disponibile offline',
      'offlineFailed': 'Download offline non riuscito',
      'offlineStorage': 'Archivio offline',
      'clearMapCache': 'Svuota cache mappa',
      'cacheCleared': 'Cache mappa svuotata',
      'deleteOfflineMap': 'Eliminare la mappa offline?',
      'noOfflineMaps': 'Nessuna mappa offline',
      'noOfflineMapsHint':
          'Apri Percorsi e scarica la mappa di un itinerario salvato.',
      'storageUsed': 'Spazio usato',
      'outdoor': 'Outdoor',
      'outdoorHint':
          'Strumenti rapidi per autonomia, rientro e sicurezza sul sentiero.',
      'batteryMode': 'Modalità batteria',
      'batteryPerformance': 'Prestazioni',
      'batteryBalanced': 'Bilanciata',
      'batterySaver': 'Risparmio',
      'batteryPerformanceHint': 'GPS più frequente e preciso, ideale per trail e navigazione impegnativa.',
      'batteryBalancedHint': 'Equilibrio tra precisione GPS e autonomia per la maggior parte delle uscite.',
      'batterySaverHint':
          'Riduce gli aggiornamenti GPS per prolungare l’autonomia.',
      'backToCar': 'Back to Car',
      'backToCarHint':
          'Salva il punto di parcheggio e ritrovalo anche senza rete.',
      'saveCarHere': 'Salva auto qui',
      'updateCarPosition': 'Aggiorna posizione',
      'carPositionSaved': 'Posizione auto salvata',
      'carSavedAt': 'Salvata',
      'openBackToCar': 'Apri Back to Car',
      'clearCar': 'Rimuovi posizione auto',
      'clearCarHint': 'Il punto salvato verrà eliminato.',
      'safetyCheck': 'Safety Check',
      'safetyCheckHint':
          'Controlla batteria, GPS, permessi e mappe offline prima di partire.',
      'refresh': 'Aggiorna',
      'battery': 'Batteria',
      'systemBatterySaver': 'Risparmio sistema',
      'gpsPermission': 'Permesso GPS',
      'locationServices': 'Servizi posizione',
      'offlineMap': 'Mappa offline',
      'sharePosition': 'Condividi posizione',
      'sharePositionHint': 'Condividi le coordinate correnti con un contatto.',
      'sharedPositionMessage': 'La mia posizione da TrailPath',
      'sharePositionError': 'Impossibile condividere la posizione',
      'distanceToCar': 'Distanza dall’auto',
      'direction': 'Direzione',
      'waitingForGps': 'In attesa del GPS',
      'gpsEvery': 'Aggiornamento GPS ogni',
    },
    'en': {
      'safetyLocationOn': 'Enabled',
      'safetyLocationOff': 'Disabled',
      'safetyOfflineDownloaded':
          'At least one region downloaded; route coverage not verified',
      'safetyOfflineNone': 'No complete region; coverage not verified',
      'safetyOfflineUnknown': 'Download and coverage not verified',
      'safetySaverOn': 'On (may limit GPS)',
      'safetySaverOff': 'Off',
      'safetyGrantedForeground': 'Granted while using the app',
      'safetyObservationSummary':
          'Last check: {attention} to review · {uncertain} not verified',
      'safetyGranted': 'Granted',
      'safetyDenied': 'Denied',
      'safetyPermanentlyDenied': 'Permanently denied',
      'safetyRestricted': 'Restricted',
      'safetyUnknown': 'Not verified',
      'safetyUnsupported': 'Unsupported',
      'safetyNotifications': 'Notifications',
      'safetyForegroundHint': 'These checks describe settings, not guaranteed background recording. Check device battery restrictions and test GPS before departure.',
      'safetyAppSettings': 'App settings',
      'safetyLocationSettings': 'Location settings',
      'safetySettingsUnavailable': 'Settings unavailable',
      'onboardingTitle': 'Before you head out',
      'onboardingIntro': 'TrailPath helps you plan outdoor routes and, when GPS is available, record and follow saved routes even without a network.',
      'onboardingPlanTitle': 'Plan on paths and roads',
      'onboardingPlanBody': 'Tap the map, search for a place or draw a trace. TrailPath snaps the route to the OSM network when available.',
      'onboardingOfflineTitle': 'Prepare an offline map',
      'onboardingOfflineBody': 'Download the route area before you leave and check that the download is complete and coverage is sufficient. Areas that have not been downloaded may not be visible offline.',
      'onboardingRecordTitle': 'Record and navigate',
      'onboardingRecordBody': 'Use GPS to record an activity, follow saved routes and return to a saved car position.',
      'onboardingPrivacy': 'Saved routes and recorded activities are stored on this device. Online features send requested map areas, search text or route coordinates, including for elevation, to external services. Location is used for GPS features; you can choose to share GPX files or your position.',
      'onboardingStart': 'Start TrailPath',
      'planner': 'Plan',
      'record': 'Record',
      'routes': 'Routes',
      'searchPlace': 'Search place or trail',
      'noSearchResults': 'No results found',
      'searchFailed': 'Search is unavailable. Try again later',
      'createRoute': 'Create a route',
      'tapMapHint': 'Tap the map to add the first point',
      'distance': 'Distance',
      'ascent': 'Ascent',
      'duration': 'Time',
      'readyToRecord': 'Ready to record',
      'startRecording': 'Start recording',
      'yourRoutes': 'Your routes',
      'noRoutes': 'No saved routes',
      'noRoutesHint': 'Routes you plan will appear here.',
      'foundationReady': 'Map and location active',
      'mapLayers': 'Map layers',
      'centerLocation': 'Center on my location',
      'locationServiceOff': 'Turn on location services',
      'locationUnavailable': 'Location temporarily unavailable',
      'locationPermissionNeeded': 'Allow location access',
      'locationReady': 'GPS active',
      'locationWaiting': 'Waiting for location',
      'tapMapContinue': 'Tap the map to add more points',
      'pointsShort': 'pts',
      'waypoints': 'Points',
      'undo': 'Undo',
      'redo': 'Redo',
      'clear': 'Clear',
      'saveRoute': 'Save route',
      'save': 'Save',
      'cancel': 'Cancel',
      'route': 'Route',
      'routeName': 'Route name',
      'routeSaved': 'Route saved',
      'routeSavedDraftRetained':
          'Route saved. The current draft has not been cleared.',
      'routeSaveFailed': 'Could not save the route. Try again.',
      'profileHiking': 'Hiking',
      'profileTrailRun': 'Trail run',
      'profileWalking': 'Walking',
      'profileMtb': 'MTB',
      'profileCycling': 'Cycling',
      'profileDogWalk': 'Dog walk',
      'delete': 'Delete',
      'deleteRoute': 'Delete route?',
      'routingReady': 'Routing ready',
      'routingCalculating': 'Routing along paths and roads…',
      'routeSnapped': 'Route snapped to the OSM network',
      'routeUnavailable': 'Routing unavailable: adjust the points or try again',
      'routeLocalFallback': 'Local or GPX route not snapped to the network',
      'routeEditHint':
          'Tap the route line to edit it; drag points to move them.',
      'routeEditActive': 'Edit mode: drag the white points between waypoints to insert new ones.',
      'routeDragActive':
          'Dragging: release to recalculate only the edited span.',
      'traceMode': 'Draw route',
      'traceHint': 'Draw mode: drag your finger over the map along the path you want to follow.',
      'traceDrawing': 'Keep drawing; on release TrailPath will snap the trace to the OSM network.',
      'traceProcessing': 'Turning your gesture into a real route…',
      'traceTooShort': 'Draw a slightly longer segment.',
      'traceFailed': 'Could not turn the gesture into a route.',
      'routePressTooFar': 'Long-press closer to the route line.',
      'waypointSelected': 'Selected point',
      'removeWaypoint': 'Remove',
      'moveWaypointEarlier': 'Move waypoint earlier',
      'moveWaypointLater': 'Move waypoint later',
      'elevationProfile': 'Elevation profile',
      'showElevationOnMap': 'Show this point on the map',
      'elevation': 'Elevation',
      'descent': 'Descent',
      'grade': 'Grade',
      'elevationLoading': 'Calculating elevation and ascent…',
      'elevationUnavailable': 'Elevation profile unavailable',
      'importGpx': 'Import GPX',
      'shareGpx': 'Share GPX',
      'gpxImported': 'GPX imported',
      'gpxImportError': 'Could not import this GPX',
      'gpxExportError': 'Could not export GPX',
      'recording': 'Recording in progress',
      'paused': 'Recording paused',
      'pause': 'Pause',
      'resume': 'Resume',
      'finish': 'Finish',
      'discard': 'Discard',
      'recoveredRecording': 'Recovered recording',
      'recoveredRecordingHint': 'An interrupted recording was found. You can resume it or discard it.',
      'activityName': 'Activity name',
      'activitySaved': 'Activity saved',
      'activityTooShort': 'Track is too short to save',
      'currentPace': 'Pace',
      'gpsAccuracy': 'GPS accuracy',
      'backgroundRecording': 'GPS recording continues in background',
      'yourActivities': 'Your activities',
      'noActivities': 'No recorded activities',
      'noActivitiesHint': 'Completed activities will appear here.',
      'deleteActivity': 'Delete activity?',
      'navigate': 'Navigate',
      'navigationActive': 'Navigation active',
      'offRoute': 'Off route',
      'backOnRoute': 'Back on route',
      'arrived': 'Arrived',
      'remainingDistance': 'Remaining',
      'routeProgress': 'Progress',
      'distanceFromRoute': 'From route',
      'backToRouteHint': 'Head back toward the route line shown on the map.',
      'offline': 'Offline',
      'offlineMaps': 'Offline maps',
      'offlineHint': 'Download the area for a saved route and check coverage before leaving. With GPS available, saved-route navigation can work offline; online search, route calculation and elevation lookup require a connection.',
      'downloadOffline': 'Download map',
      'downloadingOffline': 'Downloading map…',
      'offlineReady': 'Available offline',
      'offlineFailed': 'Offline download failed',
      'offlineStorage': 'Offline storage',
      'clearMapCache': 'Clear map cache',
      'cacheCleared': 'Map cache cleared',
      'deleteOfflineMap': 'Delete offline map?',
      'noOfflineMaps': 'No offline maps',
      'noOfflineMapsHint':
          'Open Routes and download the map for a saved route.',
      'storageUsed': 'Storage used',
      'outdoor': 'Outdoor',
      'outdoorHint':
          'Quick tools for battery life, return guidance and trail safety.',
      'batteryMode': 'Battery mode',
      'batteryPerformance': 'Performance',
      'batteryBalanced': 'Balanced',
      'batterySaver': 'Saver',
      'batteryPerformanceHint':
          'More frequent, precise GPS for demanding trails and navigation.',
      'batteryBalancedHint':
          'Balances GPS precision and battery life for most outings.',
      'batterySaverHint': 'Reduces GPS updates to extend battery life.',
      'backToCar': 'Back to Car',
      'backToCarHint': 'Save your parking point and find it again even without a connection.',
      'saveCarHere': 'Save car here',
      'updateCarPosition': 'Update position',
      'carPositionSaved': 'Car position saved',
      'carSavedAt': 'Saved',
      'openBackToCar': 'Open Back to Car',
      'clearCar': 'Remove car position',
      'clearCarHint': 'The saved return point will be deleted.',
      'safetyCheck': 'Safety Check',
      'safetyCheckHint':
          'Check battery, GPS, permissions and offline maps before leaving.',
      'refresh': 'Refresh',
      'battery': 'Battery',
      'systemBatterySaver': 'System saver',
      'gpsPermission': 'GPS permission',
      'locationServices': 'Location services',
      'offlineMap': 'Offline map',
      'sharePosition': 'Share position',
      'sharePositionHint': 'Share your current coordinates with a contact.',
      'sharedPositionMessage': 'My position from TrailPath',
      'sharePositionError': 'Could not share your position',
      'distanceToCar': 'Distance to car',
      'direction': 'Direction',
      'waitingForGps': 'Waiting for GPS',
      'gpsEvery': 'GPS update every',
    },
    'es': {
      'safetyLocationOn': 'Activos',
      'safetyLocationOff': 'Desactivados',
      'safetyOfflineDownloaded':
          'Al menos una región descargada; cobertura de la ruta no verificada',
      'safetyOfflineNone': 'Ninguna región completa; cobertura no verificada',
      'safetyOfflineUnknown': 'Descarga y cobertura no verificadas',
      'safetySaverOn': 'Activo (puede limitar el GPS)',
      'safetySaverOff': 'Desactivado',
      'safetyGrantedForeground': 'Permitido mientras se usa la aplicación',
      'safetyObservationSummary': 'Última comprobación: {attention} por revisar · {uncertain} sin verificar',
      'safetyGranted': 'Permitido',
      'safetyDenied': 'Denegado',
      'safetyPermanentlyDenied': 'Denegado permanentemente',
      'safetyRestricted': 'Restringido',
      'safetyUnknown': 'No verificado',
      'safetyUnsupported': 'No compatible',
      'safetyNotifications': 'Notificaciones',
      'safetyForegroundHint': 'Estas comprobaciones describen los ajustes, no garantizan la grabación en segundo plano. Revisa las restricciones de batería y prueba el GPS antes de salir.',
      'safetyAppSettings': 'Ajustes de la aplicación',
      'safetyLocationSettings': 'Ajustes de ubicación',
      'safetySettingsUnavailable': 'Ajustes no disponibles',
      'onboardingTitle': 'Antes de salir',
      'onboardingIntro': 'TrailPath te ayuda a planificar rutas al aire libre y, si el GPS está disponible, a registrar y seguir rutas guardadas incluso sin conexión.',
      'onboardingPlanTitle': 'Planifica por caminos y carreteras',
      'onboardingPlanBody': 'Toca el mapa, busca un lugar o dibuja el trazado. TrailPath ajusta la ruta a la red OSM cuando está disponible.',
      'onboardingOfflineTitle': 'Prepara un mapa offline',
      'onboardingOfflineBody': 'Descarga la zona de la ruta antes de salir y comprueba que la descarga esté completa y la cobertura sea suficiente. Las zonas no descargadas podrían no verse sin conexión.',
      'onboardingRecordTitle': 'Registra y navega',
      'onboardingRecordBody': 'Usa el GPS para registrar una actividad, seguir rutas guardadas y volver a la posición del coche.',
      'onboardingPrivacy': 'Las rutas guardadas y las actividades registradas se almacenan en este dispositivo. Las funciones en línea envían a servicios externos las zonas solicitadas del mapa, los textos de búsqueda o las coordenadas de la ruta, incluso para consultar altitudes. La ubicación se usa para las funciones GPS; puedes compartir archivos GPX o tu posición si lo deseas.',
      'onboardingStart': 'Empezar con TrailPath',
      'planner': 'Planificar',
      'record': 'Registrar',
      'routes': 'Rutas',
      'searchPlace': 'Buscar lugar o sendero',
      'noSearchResults': 'No se encontraron resultados',
      'searchFailed': 'La búsqueda no está disponible. Inténtalo de nuevo',
      'createRoute': 'Crear una ruta',
      'tapMapHint': 'Toca el mapa para añadir el primer punto',
      'distance': 'Distancia',
      'ascent': 'Ascenso',
      'duration': 'Tiempo',
      'readyToRecord': 'Listo para registrar',
      'startRecording': 'Iniciar registro',
      'yourRoutes': 'Tus rutas',
      'noRoutes': 'No hay rutas guardadas',
      'noRoutesHint': 'Las rutas planificadas aparecerán aquí.',
      'foundationReady': 'Mapa y ubicación activos',
      'mapLayers': 'Capas del mapa',
      'centerLocation': 'Centrar en mi ubicación',
      'locationServiceOff': 'Activa los servicios de ubicación',
      'locationUnavailable': 'Ubicación temporalmente no disponible',
      'locationPermissionNeeded': 'Permite el acceso a la ubicación',
      'locationReady': 'GPS activo',
      'locationWaiting': 'Esperando ubicación',
      'tapMapContinue': 'Toca el mapa para añadir más puntos',
      'pointsShort': 'pts',
      'waypoints': 'Puntos',
      'undo': 'Deshacer',
      'redo': 'Rehacer',
      'clear': 'Limpiar',
      'saveRoute': 'Guardar ruta',
      'save': 'Guardar',
      'cancel': 'Cancelar',
      'route': 'Ruta',
      'routeName': 'Nombre de la ruta',
      'routeSaved': 'Ruta guardada',
      'routeSavedDraftRetained':
          'Ruta guardada. No se ha borrado el borrador actual.',
      'routeSaveFailed': 'No se pudo guardar la ruta. Inténtalo de nuevo.',
      'profileHiking': 'Senderismo',
      'profileTrailRun': 'Trail run',
      'profileWalking': 'Paseo',
      'profileMtb': 'MTB',
      'profileCycling': 'Bici',
      'profileDogWalk': 'Perro',
      'delete': 'Eliminar',
      'deleteRoute': '¿Eliminar la ruta?',
      'routingReady': 'Routing listo',
      'routingCalculating': 'Calculando por caminos y carreteras…',
      'routeSnapped': 'Ruta ajustada a la red OSM',
      'routeUnavailable':
          'Routing no disponible: ajusta los puntos o inténtalo de nuevo',
      'routeLocalFallback': 'Ruta local o GPX sin ajustar a la red',
      'routeEditHint': 'Toca la línea del recorrido para editarla; arrastra los puntos para moverlos.',
      'routeEditActive': 'Edición activa: arrastra los puntos blancos entre etapas para insertar nuevos.',
      'routeDragActive':
          'Arrastrando: suelta para recalcular solo el tramo modificado.',
      'traceMode': 'Dibujar ruta',
      'traceHint': 'Modo dibujo: arrastra el dedo por el mapa siguiendo el camino deseado.',
      'traceDrawing': 'Sigue dibujando; al soltar TrailPath ajustará el trazo a la red OSM.',
      'traceProcessing': 'Convirtiendo el gesto en una ruta real…',
      'traceTooShort': 'Dibuja un tramo un poco más largo.',
      'traceFailed': 'No se pudo convertir el gesto en una ruta.',
      'routePressTooFar': 'Mantén pulsado más cerca de la línea del recorrido.',
      'waypointSelected': 'Punto seleccionado',
      'removeWaypoint': 'Quitar',
      'moveWaypointEarlier': 'Mover punto antes',
      'moveWaypointLater': 'Mover punto después',
      'elevationProfile': 'Perfil de elevación',
      'showElevationOnMap': 'Mostrar este punto en el mapa',
      'elevation': 'Altitud',
      'descent': 'Descenso',
      'grade': 'Pendiente',
      'elevationLoading': 'Calculando altitud y desnivel…',
      'elevationUnavailable': 'Perfil de elevación no disponible',
      'importGpx': 'Importar GPX',
      'shareGpx': 'Compartir GPX',
      'gpxImported': 'GPX importado',
      'gpxImportError': 'No se pudo importar este GPX',
      'gpxExportError': 'No se pudo exportar el GPX',
      'recording': 'Registro en curso',
      'paused': 'Registro en pausa',
      'pause': 'Pausa',
      'resume': 'Reanudar',
      'finish': 'Finalizar',
      'discard': 'Descartar',
      'recoveredRecording': 'Registro recuperado',
      'recoveredRecordingHint': 'Se encontró un registro interrumpido. Puedes reanudarlo o descartarlo.',
      'activityName': 'Nombre de actividad',
      'activitySaved': 'Actividad guardada',
      'activityTooShort': 'La ruta es demasiado corta para guardarla',
      'currentPace': 'Ritmo',
      'gpsAccuracy': 'Precisión GPS',
      'backgroundRecording': 'El GPS continúa registrando en segundo plano',
      'yourActivities': 'Tus actividades',
      'noActivities': 'No hay actividades registradas',
      'noActivitiesHint': 'Las actividades completadas aparecerán aquí.',
      'deleteActivity': '¿Eliminar la actividad?',
      'navigate': 'Navegar',
      'navigationActive': 'Navegación activa',
      'offRoute': 'Fuera de ruta',
      'backOnRoute': 'De nuevo en ruta',
      'arrived': 'Has llegado',
      'remainingDistance': 'Restante',
      'routeProgress': 'Progreso',
      'distanceFromRoute': 'De la ruta',
      'backToRouteHint': 'Vuelve hacia la línea de ruta mostrada en el mapa.',
      'offline': 'Offline',
      'offlineMaps': 'Mapas offline',
      'offlineHint': 'Descarga la zona de una ruta guardada y comprueba la cobertura antes de salir. Si el GPS está disponible, la navegación por rutas guardadas puede funcionar sin conexión; la búsqueda en línea, el cálculo de rutas y la consulta de altitudes requieren conexión.',
      'downloadOffline': 'Descargar mapa',
      'downloadingOffline': 'Descargando mapa…',
      'offlineReady': 'Disponible offline',
      'offlineFailed': 'Error al descargar el mapa offline',
      'offlineStorage': 'Almacenamiento offline',
      'clearMapCache': 'Vaciar caché del mapa',
      'cacheCleared': 'Caché del mapa vaciada',
      'deleteOfflineMap': '¿Eliminar mapa offline?',
      'noOfflineMaps': 'No hay mapas offline',
      'noOfflineMapsHint':
          'Abre Rutas y descarga el mapa de una ruta guardada.',
      'storageUsed': 'Espacio usado',
      'outdoor': 'Outdoor',
      'outdoorHint':
          'Herramientas rápidas para autonomía, regreso y seguridad en ruta.',
      'batteryMode': 'Modo de batería',
      'batteryPerformance': 'Rendimiento',
      'batteryBalanced': 'Equilibrado',
      'batterySaver': 'Ahorro',
      'batteryPerformanceHint':
          'GPS más frecuente y preciso para rutas y navegación exigentes.',
      'batteryBalancedHint':
          'Equilibra precisión GPS y autonomía para la mayoría de salidas.',
      'batterySaverHint':
          'Reduce las actualizaciones GPS para alargar la batería.',
      'backToCar': 'Back to Car',
      'backToCarHint':
          'Guarda el punto de aparcamiento y vuelve incluso sin conexión.',
      'saveCarHere': 'Guardar coche aquí',
      'updateCarPosition': 'Actualizar posición',
      'carPositionSaved': 'Posición del coche guardada',
      'carSavedAt': 'Guardado',
      'openBackToCar': 'Abrir Back to Car',
      'clearCar': 'Eliminar posición del coche',
      'clearCarHint': 'Se eliminará el punto guardado.',
      'safetyCheck': 'Safety Check',
      'safetyCheckHint':
          'Comprueba batería, GPS, permisos y mapas offline antes de salir.',
      'refresh': 'Actualizar',
      'battery': 'Batería',
      'systemBatterySaver': 'Ahorro del sistema',
      'gpsPermission': 'Permiso GPS',
      'locationServices': 'Servicios de ubicación',
      'offlineMap': 'Mapa offline',
      'sharePosition': 'Compartir posición',
      'sharePositionHint': 'Comparte tus coordenadas actuales con un contacto.',
      'sharedPositionMessage': 'Mi posición desde TrailPath',
      'sharePositionError': 'No se pudo compartir la posición',
      'distanceToCar': 'Distancia al coche',
      'direction': 'Dirección',
      'waitingForGps': 'Esperando GPS',
      'gpsEvery': 'Actualización GPS cada',
    },
    'fr': {
      'safetyLocationOn': 'Activés',
      'safetyLocationOff': 'Désactivés',
      'safetyOfflineDownloaded': 'Au moins une région téléchargée ; couverture du parcours non vérifiée',
      'safetyOfflineNone': 'Aucune région complète ; couverture non vérifiée',
      'safetyOfflineUnknown': 'Téléchargement et couverture non vérifiés',
      'safetySaverOn': 'Activé (peut limiter le GPS)',
      'safetySaverOff': 'Désactivé',
      'safetyGrantedForeground':
          'Autorisé pendant l’utilisation de l’application',
      'safetyObservationSummary': 'Dernière vérification : {attention} à contrôler · {uncertain} non vérifiés',
      'safetyGranted': 'Autorisé',
      'safetyDenied': 'Refusé',
      'safetyPermanentlyDenied': 'Refusé définitivement',
      'safetyRestricted': 'Restreint',
      'safetyUnknown': 'Non vérifié',
      'safetyUnsupported': 'Non pris en charge',
      'safetyNotifications': 'Notifications',
      'safetyForegroundHint': 'Ces contrôles décrivent les réglages, sans garantir l’enregistrement en arrière-plan. Vérifiez les restrictions de batterie et testez le GPS avant de partir.',
      'safetyAppSettings': 'Réglages de l’application',
      'safetyLocationSettings': 'Réglages de localisation',
      'safetySettingsUnavailable': 'Réglages indisponibles',
      'onboardingTitle': 'Avant de partir',
      'onboardingIntro': 'TrailPath vous aide à planifier des parcours en plein air et, si le GPS est disponible, à enregistrer et suivre des parcours sauvegardés même sans réseau.',
      'onboardingPlanTitle': 'Planifiez sur chemins et routes',
      'onboardingPlanBody': 'Touchez la carte, recherchez un lieu ou dessinez la trace. TrailPath cale le parcours sur le réseau OSM lorsqu’il est disponible.',
      'onboardingOfflineTitle': 'Préparez une carte hors ligne',
      'onboardingOfflineBody': 'Téléchargez la zone du parcours avant de partir, puis vérifiez que le téléchargement est terminé et que la couverture est suffisante. Les zones non téléchargées peuvent ne pas être visibles hors ligne.',
      'onboardingRecordTitle': 'Enregistrez et naviguez',
      'onboardingRecordBody': 'Utilisez le GPS pour enregistrer une activité, suivre des parcours sauvegardés et retrouver la position de la voiture.',
      'onboardingPrivacy': 'Les parcours sauvegardés et les activités enregistrées sont stockés sur cet appareil. Les fonctions en ligne transmettent à des services externes les zones cartographiques demandées, les recherches ou les coordonnées de parcours, notamment pour l’altitude. La localisation sert aux fonctions GPS ; vous pouvez choisir de partager des fichiers GPX ou votre position.',
      'onboardingStart': 'Commencer avec TrailPath',
      'planner': 'Planifier',
      'record': 'Enregistrer',
      'routes': 'Parcours',
      'searchPlace': 'Rechercher un lieu ou sentier',
      'noSearchResults': 'Aucun résultat trouvé',
      'searchFailed': 'Recherche indisponible. Réessayez plus tard',
      'createRoute': 'Créer un parcours',
      'tapMapHint': 'Touchez la carte pour ajouter le premier point',
      'distance': 'Distance',
      'ascent': 'Montée',
      'duration': 'Temps',
      'readyToRecord': 'Prêt à enregistrer',
      'startRecording': 'Démarrer',
      'yourRoutes': 'Vos parcours',
      'noRoutes': 'Aucun parcours enregistré',
      'noRoutesHint': 'Vos parcours planifiés apparaîtront ici.',
      'foundationReady': 'Carte et position actives',
      'mapLayers': 'Couches de carte',
      'centerLocation': 'Centrer sur ma position',
      'locationServiceOff': 'Activez les services de localisation',
      'locationUnavailable': 'Position temporairement indisponible',
      'locationPermissionNeeded': 'Autorisez l’accès à la position',
      'locationReady': 'GPS actif',
      'locationWaiting': 'En attente de la position',
      'tapMapContinue': 'Touchez la carte pour ajouter des points',
      'pointsShort': 'pts',
      'waypoints': 'Points',
      'undo': 'Annuler',
      'redo': 'Rétablir',
      'clear': 'Effacer',
      'saveRoute': 'Enregistrer',
      'save': 'Enregistrer',
      'cancel': 'Annuler',
      'route': 'Parcours',
      'routeName': 'Nom du parcours',
      'routeSaved': 'Parcours enregistré',
      'routeSavedDraftRetained':
          'Parcours enregistré. Le brouillon actuel est conservé.',
      'routeSaveFailed': 'Impossible d’enregistrer le parcours. Réessayez.',
      'profileHiking': 'Randonnée',
      'profileTrailRun': 'Trail',
      'profileWalking': 'Marche',
      'profileMtb': 'VTT',
      'profileCycling': 'Vélo',
      'profileDogWalk': 'Chien',
      'delete': 'Supprimer',
      'deleteRoute': 'Supprimer le parcours ?',
      'routingReady': 'Routage prêt',
      'routingCalculating': 'Calcul sur chemins et routes…',
      'routeSnapped': 'Parcours calé sur le réseau OSM',
      'routeUnavailable':
          'Itinéraire indisponible : modifiez les points ou réessayez',
      'routeLocalFallback': 'Itinéraire local ou GPX non accroché au réseau',
      'routeEditHint': 'Touchez la ligne du parcours pour la modifier ; faites glisser les points pour les déplacer.',
      'routeEditActive': 'Modification active : faites glisser les points blancs entre les étapes pour en insérer.',
      'routeDragActive': 'Déplacement en cours : relâchez pour recalculer uniquement le tronçon modifié.',
      'traceMode': 'Dessiner l’itinéraire',
      'traceHint': 'Mode dessin : faites glisser votre doigt sur la carte le long du chemin souhaité.',
      'traceDrawing': 'Continuez à dessiner ; au relâchement TrailPath accrochera le tracé au réseau OSM.',
      'traceProcessing': 'Conversion du geste en itinéraire réel…',
      'traceTooShort': 'Dessinez un tronçon un peu plus long.',
      'traceFailed': 'Impossible de convertir le geste en itinéraire.',
      'routePressTooFar':
          'Effectuez un appui long plus près de la ligne du parcours.',
      'waypointSelected': 'Point sélectionné',
      'removeWaypoint': 'Retirer',
      'moveWaypointEarlier': 'Déplacer le point avant',
      'moveWaypointLater': 'Déplacer le point après',
      'elevationProfile': 'Profil altimétrique',
      'showElevationOnMap': 'Afficher ce point sur la carte',
      'elevation': 'Altitude',
      'descent': 'Descente',
      'grade': 'Pente',
      'elevationLoading': 'Calcul de l’altitude et du dénivelé…',
      'elevationUnavailable': 'Profil altimétrique indisponible',
      'importGpx': 'Importer GPX',
      'shareGpx': 'Partager GPX',
      'gpxImported': 'GPX importé',
      'gpxImportError': 'Impossible d’importer ce GPX',
      'gpxExportError': 'Impossible d’exporter le GPX',
      'recording': 'Enregistrement en cours',
      'paused': 'Enregistrement en pause',
      'pause': 'Pause',
      'resume': 'Reprendre',
      'finish': 'Terminer',
      'discard': 'Supprimer',
      'recoveredRecording': 'Enregistrement récupéré',
      'recoveredRecordingHint': 'Un enregistrement interrompu a été trouvé. Vous pouvez le reprendre ou le supprimer.',
      'activityName': 'Nom de l’activité',
      'activitySaved': 'Activité enregistrée',
      'activityTooShort': 'Trace trop courte pour être enregistrée',
      'currentPace': 'Allure',
      'gpsAccuracy': 'Précision GPS',
      'backgroundRecording': 'Le GPS continue en arrière-plan',
      'yourActivities': 'Vos activités',
      'noActivities': 'Aucune activité enregistrée',
      'noActivitiesHint': 'Les activités terminées apparaîtront ici.',
      'deleteActivity': 'Supprimer l’activité ?',
      'navigate': 'Naviguer',
      'navigationActive': 'Navigation active',
      'offRoute': 'Hors parcours',
      'backOnRoute': 'De retour sur le parcours',
      'arrived': 'Arrivé',
      'remainingDistance': 'Restant',
      'routeProgress': 'Progression',
      'distanceFromRoute': 'Du parcours',
      'backToRouteHint':
          'Revenez vers la ligne du parcours affichée sur la carte.',
      'offline': 'Hors ligne',
      'offlineMaps': 'Cartes hors ligne',
      'offlineHint': 'Téléchargez la zone d’un parcours sauvegardé et vérifiez la couverture avant de partir. Si le GPS est disponible, la navigation sur des parcours sauvegardés peut fonctionner hors ligne ; les recherches en ligne, le calcul d’itinéraires et la consultation des altitudes nécessitent une connexion.',
      'downloadOffline': 'Télécharger la carte',
      'downloadingOffline': 'Téléchargement…',
      'offlineReady': 'Disponible hors ligne',
      'offlineFailed': 'Échec du téléchargement hors ligne',
      'offlineStorage': 'Stockage hors ligne',
      'clearMapCache': 'Vider le cache de la carte',
      'cacheCleared': 'Cache de la carte vidé',
      'deleteOfflineMap': 'Supprimer la carte hors ligne ?',
      'noOfflineMaps': 'Aucune carte hors ligne',
      'noOfflineMapsHint':
          'Ouvrez Parcours et téléchargez la carte d’un parcours enregistré.',
      'storageUsed': 'Espace utilisé',
      'outdoor': 'Outdoor',
      'outdoorHint':
          'Outils rapides pour autonomie, retour et sécurité sur le terrain.',
      'batteryMode': 'Mode batterie',
      'batteryPerformance': 'Performance',
      'batteryBalanced': 'Équilibré',
      'batterySaver': 'Économie',
      'batteryPerformanceHint':
          'GPS plus fréquent et précis pour les parcours exigeants.',
      'batteryBalancedHint':
          'Équilibre précision GPS et autonomie pour la plupart des sorties.',
      'batterySaverHint':
          'Réduit les mises à jour GPS pour prolonger l’autonomie.',
      'backToCar': 'Back to Car',
      'backToCarHint':
          'Enregistrez votre parking et retrouvez-le même sans réseau.',
      'saveCarHere': 'Enregistrer la voiture ici',
      'updateCarPosition': 'Mettre à jour',
      'carPositionSaved': 'Position de la voiture enregistrée',
      'carSavedAt': 'Enregistrée',
      'openBackToCar': 'Ouvrir Back to Car',
      'clearCar': 'Supprimer la position voiture',
      'clearCarHint': 'Le point enregistré sera supprimé.',
      'safetyCheck': 'Safety Check',
      'safetyCheckHint': 'Vérifiez batterie, GPS, autorisations et cartes hors ligne avant de partir.',
      'refresh': 'Actualiser',
      'battery': 'Batterie',
      'systemBatterySaver': 'Économie système',
      'gpsPermission': 'Autorisation GPS',
      'locationServices': 'Services de localisation',
      'offlineMap': 'Carte hors ligne',
      'sharePosition': 'Partager la position',
      'sharePositionHint':
          'Partagez vos coordonnées actuelles avec un contact.',
      'sharedPositionMessage': 'Ma position depuis TrailPath',
      'sharePositionError': 'Impossible de partager la position',
      'distanceToCar': 'Distance à la voiture',
      'direction': 'Direction',
      'waitingForGps': 'En attente du GPS',
      'gpsEvery': 'Mise à jour GPS toutes les',
    },
    'pt': {
      'safetyLocationOn': 'Ativos',
      'safetyLocationOff': 'Desativados',
      'safetyOfflineDownloaded': 'Pelo menos uma região descarregada; cobertura do trajeto não verificada',
      'safetyOfflineNone': 'Nenhuma região completa; cobertura não verificada',
      'safetyOfflineUnknown': 'Transferência e cobertura não verificadas',
      'safetySaverOn': 'Ativo (pode limitar o GPS)',
      'safetySaverOff': 'Desativado',
      'safetyGrantedForeground': 'Permitido durante a utilização da aplicação',
      'safetyObservationSummary': 'Última verificação: {attention} a verificar · {uncertain} não verificados',
      'safetyGranted': 'Permitido',
      'safetyDenied': 'Negado',
      'safetyPermanentlyDenied': 'Negado permanentemente',
      'safetyRestricted': 'Restrito',
      'safetyUnknown': 'Não verificado',
      'safetyUnsupported': 'Não suportado',
      'safetyNotifications': 'Notificações',
      'safetyForegroundHint': 'Estas verificações descrevem as definições, sem garantir a gravação em segundo plano. Verifique as restrições de bateria e teste o GPS antes de sair.',
      'safetyAppSettings': 'Definições da aplicação',
      'safetyLocationSettings': 'Definições de localização',
      'safetySettingsUnavailable': 'Definições indisponíveis',
      'onboardingTitle': 'Antes de sair',
      'onboardingIntro': 'O TrailPath ajuda a planear percursos ao ar livre e, se o GPS estiver disponível, a gravar e seguir percursos guardados mesmo sem rede.',
      'onboardingPlanTitle': 'Planeie em trilhos e estradas',
      'onboardingPlanBody': 'Toque no mapa, procure um local ou desenhe o traçado. O TrailPath ajusta o percurso à rede OSM quando disponível.',
      'onboardingOfflineTitle': 'Prepare um mapa offline',
      'onboardingOfflineBody': 'Descarregue a zona do percurso antes de sair e confirme que a transferência está concluída e a cobertura é suficiente. As zonas não descarregadas poderão não ser visíveis offline.',
      'onboardingRecordTitle': 'Grave e navegue',
      'onboardingRecordBody': 'Use o GPS para gravar uma atividade, seguir percursos guardados e voltar à posição do carro.',
      'onboardingPrivacy': 'Os percursos guardados e as atividades gravadas são armazenados neste dispositivo. As funções online enviam a serviços externos as zonas do mapa solicitadas, os textos de pesquisa ou as coordenadas do percurso, incluindo para consultar altitudes. A localização é usada para funções GPS; pode optar por partilhar ficheiros GPX ou a sua posição.',
      'onboardingStart': 'Começar com TrailPath',
      'planner': 'Planear',
      'record': 'Gravar',
      'routes': 'Percursos',
      'searchPlace': 'Pesquisar local ou trilho',
      'noSearchResults': 'Nenhum resultado encontrado',
      'searchFailed': 'Pesquisa indisponível. Tente novamente mais tarde',
      'createRoute': 'Criar um percurso',
      'tapMapHint': 'Toque no mapa para adicionar o primeiro ponto',
      'distance': 'Distância',
      'ascent': 'Subida',
      'duration': 'Tempo',
      'readyToRecord': 'Pronto para gravar',
      'startRecording': 'Iniciar gravação',
      'yourRoutes': 'Os seus percursos',
      'noRoutes': 'Nenhum percurso guardado',
      'noRoutesHint': 'Os percursos planeados aparecerão aqui.',
      'foundationReady': 'Mapa e localização ativos',
      'mapLayers': 'Camadas do mapa',
      'centerLocation': 'Centrar na minha localização',
      'locationServiceOff': 'Ative os serviços de localização',
      'locationUnavailable': 'Localização temporariamente indisponível',
      'locationPermissionNeeded': 'Permita o acesso à localização',
      'locationReady': 'GPS ativo',
      'locationWaiting': 'A aguardar localização',
      'tapMapContinue': 'Toque no mapa para adicionar mais pontos',
      'pointsShort': 'pts',
      'waypoints': 'Pontos',
      'undo': 'Anular',
      'redo': 'Refazer',
      'clear': 'Limpar',
      'saveRoute': 'Guardar percurso',
      'save': 'Guardar',
      'cancel': 'Cancelar',
      'route': 'Percurso',
      'routeName': 'Nome do percurso',
      'routeSaved': 'Percurso guardado',
      'routeSavedDraftRetained':
          'Percurso guardado. O rascunho atual não foi apagado.',
      'routeSaveFailed':
          'Não foi possível guardar o percurso. Tente novamente.',
      'profileHiking': 'Caminhada',
      'profileTrailRun': 'Trail run',
      'profileWalking': 'Passeio',
      'profileMtb': 'MTB',
      'profileCycling': 'Bicicleta',
      'profileDogWalk': 'Cão',
      'delete': 'Eliminar',
      'deleteRoute': 'Eliminar percurso?',
      'routingReady': 'Roteamento pronto',
      'routingCalculating': 'A calcular por trilhos e estradas…',
      'routeSnapped': 'Percurso ajustado à rede OSM',
      'routeUnavailable':
          'Roteamento indisponível: ajuste os pontos ou tente novamente',
      'routeLocalFallback': 'Rota local ou GPX não ajustada à rede',
      'routeEditHint': 'Toque na linha do percurso para editar; arraste os pontos para os mover.',
      'routeEditActive': 'Edição ativa: arraste os pontos brancos entre etapas para inserir novos.',
      'routeDragActive':
          'A arrastar: solte para recalcular apenas o troço alterado.',
      'traceMode': 'Desenhar rota',
      'traceHint': 'Modo desenho: arraste o dedo pelo mapa seguindo o caminho pretendido.',
      'traceDrawing': 'Continue a desenhar; ao soltar, o TrailPath ajustará o traço à rede OSM.',
      'traceProcessing': 'A converter o gesto numa rota real…',
      'traceTooShort': 'Desenhe um troço um pouco mais longo.',
      'traceFailed': 'Não foi possível converter o gesto numa rota.',
      'routePressTooFar': 'Mantenha premido mais perto da linha do percurso.',
      'waypointSelected': 'Ponto selecionado',
      'removeWaypoint': 'Remover',
      'moveWaypointEarlier': 'Mover ponto para antes',
      'moveWaypointLater': 'Mover ponto para depois',
      'elevationProfile': 'Perfil de elevação',
      'showElevationOnMap': 'Mostrar este ponto no mapa',
      'elevation': 'Altitude',
      'descent': 'Descida',
      'grade': 'Inclinação',
      'elevationLoading': 'A calcular altitude e desnível…',
      'elevationUnavailable': 'Perfil de elevação indisponível',
      'importGpx': 'Importar GPX',
      'shareGpx': 'Partilhar GPX',
      'gpxImported': 'GPX importado',
      'gpxImportError': 'Não foi possível importar este GPX',
      'gpxExportError': 'Não foi possível exportar o GPX',
      'recording': 'Gravação em curso',
      'paused': 'Gravação em pausa',
      'pause': 'Pausa',
      'resume': 'Retomar',
      'finish': 'Terminar',
      'discard': 'Descartar',
      'recoveredRecording': 'Gravação recuperada',
      'recoveredRecordingHint': 'Foi encontrada uma gravação interrompida. Pode retomá-la ou descartá-la.',
      'activityName': 'Nome da atividade',
      'activitySaved': 'Atividade guardada',
      'activityTooShort': 'Percurso demasiado curto para guardar',
      'currentPace': 'Ritmo',
      'gpsAccuracy': 'Precisão GPS',
      'backgroundRecording': 'A gravação GPS continua em segundo plano',
      'yourActivities': 'As suas atividades',
      'noActivities': 'Nenhuma atividade gravada',
      'noActivitiesHint': 'As atividades concluídas aparecerão aqui.',
      'deleteActivity': 'Eliminar atividade?',
      'navigate': 'Navegar',
      'navigationActive': 'Navegação ativa',
      'offRoute': 'Fora do percurso',
      'backOnRoute': 'De volta ao percurso',
      'arrived': 'Chegou',
      'remainingDistance': 'Restante',
      'routeProgress': 'Progresso',
      'distanceFromRoute': 'Do percurso',
      'backToRouteHint': 'Regresse à linha do percurso apresentada no mapa.',
      'offline': 'Offline',
      'offlineMaps': 'Mapas offline',
      'offlineHint': 'Descarregue a zona de um percurso guardado e confirme a cobertura antes de sair. Se o GPS estiver disponível, a navegação em percursos guardados pode funcionar offline; a pesquisa online, o cálculo de percursos e a consulta de altitudes requerem ligação.',
      'downloadOffline': 'Descarregar mapa',
      'downloadingOffline': 'A descarregar mapa…',
      'offlineReady': 'Disponível offline',
      'offlineFailed': 'Falha no download offline',
      'offlineStorage': 'Armazenamento offline',
      'clearMapCache': 'Limpar cache do mapa',
      'cacheCleared': 'Cache do mapa limpa',
      'deleteOfflineMap': 'Eliminar mapa offline?',
      'noOfflineMaps': 'Nenhum mapa offline',
      'noOfflineMapsHint':
          'Abra Percursos e descarregue o mapa de um percurso guardado.',
      'storageUsed': 'Espaço usado',
      'outdoor': 'Outdoor',
      'outdoorHint': 'Ferramentas rápidas para autonomia, regresso e segurança no percurso.',
      'batteryMode': 'Modo de bateria',
      'batteryPerformance': 'Desempenho',
      'batteryBalanced': 'Equilibrado',
      'batterySaver': 'Poupança',
      'batteryPerformanceHint':
          'GPS mais frequente e preciso para percursos exigentes.',
      'batteryBalancedHint':
          'Equilibra precisão GPS e autonomia para a maioria das saídas.',
      'batterySaverHint': 'Reduz as atualizações GPS para prolongar a bateria.',
      'backToCar': 'Back to Car',
      'backToCarHint':
          'Guarde o local do estacionamento e volte mesmo sem rede.',
      'saveCarHere': 'Guardar carro aqui',
      'updateCarPosition': 'Atualizar posição',
      'carPositionSaved': 'Posição do carro guardada',
      'carSavedAt': 'Guardada',
      'openBackToCar': 'Abrir Back to Car',
      'clearCar': 'Remover posição do carro',
      'clearCarHint': 'O ponto guardado será eliminado.',
      'safetyCheck': 'Safety Check',
      'safetyCheckHint':
          'Verifique bateria, GPS, permissões e mapas offline antes de sair.',
      'refresh': 'Atualizar',
      'battery': 'Bateria',
      'systemBatterySaver': 'Poupança do sistema',
      'gpsPermission': 'Permissão GPS',
      'locationServices': 'Serviços de localização',
      'offlineMap': 'Mapa offline',
      'sharePosition': 'Partilhar posição',
      'sharePositionHint': 'Partilhe as coordenadas atuais com um contacto.',
      'sharedPositionMessage': 'A minha posição no TrailPath',
      'sharePositionError': 'Não foi possível partilhar a posição',
      'distanceToCar': 'Distância ao carro',
      'direction': 'Direção',
      'waitingForGps': 'A aguardar GPS',
      'gpsEvery': 'Atualização GPS a cada',
    },
  };
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return AppLocalizations.supportedLocales.any(
      (candidate) => candidate.languageCode == locale.languageCode,
    );
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture(AppLocalizations(locale));
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
