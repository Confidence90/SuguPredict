/// Adresse de l'API. En développement sur émulateur Android, 10.0.2.2 désigne la machine hôte.
/// Pour un téléphone réel ou la préprod : `flutter run --dart-define=API_URL=https://…/api/v1`.
const String apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://10.0.2.2:8000/api/v1',
);
