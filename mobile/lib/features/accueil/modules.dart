import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../domain/permissions.dart';

/// Une entrée de l'accueil. Elle n'est affichée que si le rôle a la permission (SP-13).
class Module {
  const Module({
    required this.cle,
    required this.titre,
    required this.icone,
    required this.permission,
    this.route,
    this.sprint,
    this.autresPermissions = const [],
  });

  final String cle;
  final String titre;
  final IconData icone;
  final String permission;

  /// Le module est aussi visible avec l'une de ces permissions.
  final List<String> autresPermissions;

  /// Écran disponible ; null tant que le module n'est pas livré.
  final String? route;

  /// Sprint prévu pour un module pas encore livré (backlog du MVP).
  final int? sprint;
}

const modules = <Module>[
  Module(
    cle: 'caisse',
    titre: 'Caisse',
    icone: Icons.point_of_sale,
    permission: Droit.ventesEnregistrer,
    route: Routes.caisse,
  ),
  Module(
    cle: 'ventes',
    titre: 'Ventes du jour',
    icone: Icons.receipt,
    permission: Droit.ventesEnregistrer,
    route: Routes.ventes,
  ),
  Module(
    cle: 'catalogue',
    titre: 'Catalogue',
    icone: Icons.inventory_2,
    permission: Droit.catalogueModifier,
    route: Routes.catalogue,
  ),
  Module(
    cle: 'reception',
    titre: 'Réception',
    icone: Icons.local_shipping,
    permission: Droit.receptionsEnregistrer,
    route: Routes.reception,
  ),
  Module(
    cle: 'stock',
    titre: 'Stock',
    icone: Icons.warehouse,
    permission: Droit.catalogueConsulter,
    route: Routes.stock,
  ),
  Module(
    cle: 'inventaire',
    titre: 'Inventaire',
    icone: Icons.fact_check,
    permission: Droit.inventairesCompter,
    route: Routes.inventaire,
  ),
  Module(
    cle: 'dettes',
    titre: 'Dettes clients',
    icone: Icons.account_balance_wallet,
    permission: Droit.ventesCredit,
    route: Routes.dettes,
  ),
  Module(
    cle: 'depenses',
    titre: 'Dépenses',
    icone: Icons.receipt_long,
    permission: Droit.depensesEnregistrer,
    route: Routes.depenses,
  ),
  Module(
    cle: 'cloture',
    titre: 'Clôture de caisse',
    icone: Icons.lock_clock,
    permission: Droit.caisseCloturer,
    route: Routes.cloture,
  ),
  Module(
    cle: 'rapports',
    titre: 'Tableau de bord',
    icone: Icons.bar_chart,
    permission: Droit.rapportsConsulter,
    route: Routes.tableauDeBord,
  ),
  Module(
    cle: 'commandes',
    titre: 'À commander',
    icone: Icons.shopping_cart_checkout,
    permission: Droit.rapportsConsulter,
    autresPermissions: [Droit.receptionsEnregistrer],
    route: Routes.aCommander,
  ),
  Module(
    cle: 'rejets',
    titre: 'Opérations à vérifier',
    icone: Icons.report_problem_outlined,
    permission: Droit.auditConsulter,
    route: Routes.rejets,
  ),
  Module(
    cle: 'employes',
    titre: 'Employés',
    icone: Icons.badge,
    permission: Droit.membresGerer,
    route: Routes.employes,
  ),
  Module(
    cle: 'aide',
    titre: 'Aide',
    icone: Icons.support_agent,
    permission: Droit.catalogueConsulter,
    route: Routes.aide,
  ),
];

Module? moduleParCle(String cle) {
  for (final m in modules) {
    if (m.cle == cle) return m;
  }
  return null;
}
