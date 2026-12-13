import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Lit un code-barres avec la caméra et renvoie sa valeur, ou null si l'utilisateur renonce.
typedef LecteurCodeBarres = Future<String?> Function(BuildContext context);

/// SP-25 — Remplaçable dans les tests, où la caméra n'existe pas.
final lecteurCodeBarresProvider = Provider<LecteurCodeBarres>(
  (ref) => scannerCodeBarres,
);

/// Formats des produits vendus en boutique (EAN/UPC) et des étiquettes maison (Code 128).
const formatsBoutique = [
  BarcodeFormat.ean13,
  BarcodeFormat.ean8,
  BarcodeFormat.upcA,
  BarcodeFormat.upcE,
  BarcodeFormat.code128,
  BarcodeFormat.code39,
];

Future<String?> scannerCodeBarres(BuildContext context) => Navigator.of(context)
    .push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const EcranScanner(),
      ),
    );

class EcranScanner extends StatefulWidget {
  const EcranScanner({super.key});

  @override
  State<EcranScanner> createState() => _EcranScannerState();
}

class _EcranScannerState extends State<EcranScanner> {
  final _controleur = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: formatsBoutique,
  );
  var _fini = false;

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  void _detecte(BarcodeCapture capture) {
    if (_fini) return;
    for (final code in capture.barcodes) {
      final valeur = code.rawValue?.trim();
      if (valeur != null && valeur.isNotEmpty) {
        _fini = true;
        Navigator.of(context).pop(valeur);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner le code-barres'),
        actions: [
          IconButton(
            tooltip: 'Lampe',
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: _controleur.toggleTorch,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controleur,
            onDetect: _detecte,
            errorBuilder: (context, erreur) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  erreur.errorCode == MobileScannerErrorCode.permissionDenied
                      ? "La caméra n'est pas autorisée. Autorisez-la dans les réglages "
                            'du téléphone, ou tapez le code à la main.'
                      : "La caméra ne démarre pas. Tapez le code à la main.",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 260,
              height: 140,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: Text(
              'Placez le code-barres dans le cadre.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}
