/// Codes d'action renvoyés par GET /moi (docs/conception/03-roles-et-permissions.md).
/// L'application s'en sert seulement pour masquer ce qui est interdit : le serveur vérifie
/// toujours les droits de son côté.
abstract final class Droit {
  static const boutiqueModifier = 'boutique.modifier';
  static const membresGerer = 'membres.gerer';
  static const catalogueConsulter = 'catalogue.consulter';
  static const catalogueModifier = 'catalogue.modifier';
  static const prixModifier = 'prix.modifier';
  static const ventesEnregistrer = 'ventes.enregistrer';
  static const ventesCredit = 'ventes.credit';
  static const ventesRemise = 'ventes.remise';
  static const ventesRemiseHorsPlafond = 'ventes.remise_hors_plafond';
  static const ventesAnnuler = 'ventes.annuler';
  static const fournisseursGerer = 'fournisseurs.gerer';
  static const receptionsEnregistrer = 'receptions.enregistrer';
  static const inventairesCompter = 'inventaires.compter';
  static const inventairesValider = 'inventaires.valider';
  static const stockAjuster = 'stock.ajuster';
  static const remboursementsEnregistrer = 'remboursements.enregistrer';
  static const auditConsulter = 'audit.consulter';
  static const depensesEnregistrer = 'depenses.enregistrer';
  static const caisseCloturer = 'caisse.cloturer';
  static const rapportsConsulter = 'rapports.consulter';
}
