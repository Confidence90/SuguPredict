from django.core.management.base import BaseCommand

from plateforme.services import envoyer_rappels_fin_essai


class Command(BaseCommand):
    help = "SP-92 — Prévient les gérants 7 jours avant la fin de leur essai (à lancer chaque jour)."

    def handle(self, *args, **options):
        envoyes = envoyer_rappels_fin_essai()
        for boutique in envoyes:
            self.stdout.write(f"Rappel envoyé : {boutique.nom} (fin le {boutique.fin_essai})")
        self.stdout.write(self.style.SUCCESS(f"{len(envoyes)} rappel(s) envoyé(s)."))
