/// Adresse de l'API. En développement sur émulateur Android, 10.0.2.2 désigne la machine hôte.
/// Pour un téléphone réel ou la préprod : `flutter run --dart-define=API_URL=https://…/api/v1`.
const String apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://10.0.2.2:8000/api/v1',
);

/// Version affichée au serveur (console admin, SP-90).
const String versionApp = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '0.2.0',
);

/// Modèle de l'appareil envoyé au serveur ; le détail exact viendra avec device_info.
const String modeleAppareil = 'Android';

/// Numéro WhatsApp du support (SP-102), au format international sans « + » :
/// `--dart-define=SUPPORT_WHATSAPP=223XXXXXXXX`. Vide : le bouton explique qu'il manque.
const String supportWhatsapp = String.fromEnvironment('SUPPORT_WHATSAPP');
