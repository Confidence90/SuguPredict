"""SP-73 — Exports CSV et PDF des ventes, du stock et des dépenses sur une période.

CSV : séparateur « ; » et BOM UTF-8, pour une ouverture directe dans Excel en français.
Chaque export porte la mention de SP-54.
"""

import csv
import io
from dataclasses import dataclass

from django.db.models import Prefetch
from django.utils import timezone

from commun.periodes import AVERTISSEMENT, bornes, fuseau
from finance.models import Depense
from stock.views import etat_stock
from ventes.models import Reglement, Vente


@dataclass
class Tableau:
    titre: str
    entetes: list[str]
    lignes: list[list]
    largeurs: list[float]  # proportions des colonnes dans le PDF


def _ventes(boutique, du, au) -> Tableau:
    debut, fin = bornes(boutique, du, au)
    tz = fuseau(boutique)
    ventes = (
        Vente.objects.filter(boutique=boutique, occurred_at__gte=debut, occurred_at__lt=fin)
        .select_related("cree_par__utilisateur", "client")
        .prefetch_related(Prefetch("reglements", queryset=Reglement.objects.all()))
        .order_by("occurred_at")
    )
    lignes = []
    for v in ventes:
        modes = {}
        for r in v.reglements.all():
            modes[r.mode] = modes.get(r.mode, 0) + r.montant
        lignes.append(
            [
                v.occurred_at.astimezone(tz).strftime("%d/%m/%Y %H:%M"),
                v.numero,
                v.cree_par.utilisateur.nom_complet,
                v.client.nom if v.client_id else "",
                v.total_brut,
                v.remise,
                v.total_net,
                modes.get("especes", 0),
                modes.get("mobile_money_declare", 0),
                modes.get("autre", 0),
                v.montant_credit,
                v.get_statut_display(),
            ]
        )
    return Tableau(
        "Ventes",
        [
            "Date",
            "Numéro",
            "Caissier",
            "Client",
            "Total brut",
            "Remise",
            "Total net",
            "Espèces",
            "Mobile money",
            "Autre",
            "Crédit",
            "Statut",
        ],
        lignes,
        [1.3, 1.1, 1.4, 1.3, 0.9, 0.7, 0.9, 0.9, 0.9, 0.7, 0.8, 0.8],
    )


def _stock(boutique, du, au) -> Tableau:
    etat = etat_stock(boutique)
    lignes = [
        [
            p["nom"],
            p["unite"],
            p["quantite"].replace(".", ","),
            p["seuil_minimum"].replace(".", ","),
            "oui" if p["sous_seuil"] else "",
            p["prix_achat_moyen"],
            p["valeur"],
        ]
        for p in etat["produits"]
    ]
    lignes.append(["Valeur totale", "", "", "", "", "", etat["valeur_totale"]])
    return Tableau(
        "Stock",
        ["Produit", "Unité", "Quantité", "Seuil", "Sous le seuil", "Prix d'achat moyen", "Valeur"],
        lignes,
        [3, 0.8, 1, 1, 1, 1.4, 1.2],
    )


def _depenses(boutique, du, au) -> Tableau:
    depenses = (
        Depense.objects.filter(boutique=boutique, archive=False, date__gte=du, date__lte=au)
        .select_related("cree_par__utilisateur")
        .order_by("date", "occurred_at")
    )
    lignes = [
        [
            d.date.strftime("%d/%m/%Y"),
            d.get_categorie_display(),
            d.montant,
            d.note,
            d.cree_par.utilisateur.nom_complet,
        ]
        for d in depenses
    ]
    lignes.append(["Total", "", sum(d.montant for d in depenses), "", ""])
    return Tableau(
        "Dépenses",
        ["Date", "Catégorie", "Montant", "Note", "Saisie par"],
        lignes,
        [1, 1.5, 1, 3, 1.5],
    )


JEUX = {"ventes": _ventes, "stock": _stock, "depenses": _depenses}


def construire(jeu, boutique, du, au) -> Tableau:
    return JEUX[jeu](boutique, du, au)


def en_csv(tableau: Tableau) -> bytes:
    sortie = io.StringIO()
    ecrivain = csv.writer(sortie, delimiter=";", lineterminator="\r\n")
    ecrivain.writerow(tableau.entetes)
    ecrivain.writerows(tableau.lignes)
    ecrivain.writerow([])
    ecrivain.writerow([AVERTISSEMENT])
    return ("﻿" + sortie.getvalue()).encode("utf-8")


def _montant(valeur):
    if isinstance(valeur, int):
        return f"{valeur:,}".replace(",", " ")
    return str(valeur)


def en_pdf(tableau: Tableau, boutique, du, au) -> bytes:
    from reportlab.lib import colors
    from reportlab.lib.pagesizes import A4, landscape
    from reportlab.lib.styles import getSampleStyleSheet
    from reportlab.lib.units import mm
    from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

    tampon = io.BytesIO()
    page = landscape(A4) if len(tableau.entetes) > 7 else A4
    doc = SimpleDocTemplate(
        tampon,
        pagesize=page,
        leftMargin=12 * mm,
        rightMargin=12 * mm,
        topMargin=12 * mm,
        bottomMargin=14 * mm,
        title=f"{tableau.titre} — {boutique.nom}",
        author="SuguPredict",
    )
    styles = getSampleStyleSheet()
    cellule = styles["BodyText"].clone("cellule", fontSize=7.5, leading=9)
    periode = (
        f"au {au:%d/%m/%Y}" if tableau.titre == "Stock" else f"du {du:%d/%m/%Y} au {au:%d/%m/%Y}"
    )
    genere = timezone.now().astimezone(fuseau(boutique))
    elements = [
        Paragraph(f"{tableau.titre} — {boutique.nom}", styles["Title"]),
        Paragraph(f"Période : {periode} · généré le {genere:%d/%m/%Y à %H:%M}", styles["Normal"]),
        Spacer(1, 4 * mm),
    ]
    donnees = [[Paragraph(f"<b>{e}</b>", cellule) for e in tableau.entetes]]
    for ligne in tableau.lignes:
        donnees.append(
            [
                Paragraph(_montant(v).replace("&", "&amp;").replace("<", "&lt;"), cellule)
                for v in ligne
            ]
        )
    if len(donnees) == 1:
        donnees.append(
            [Paragraph("Aucune donnée sur la période.", cellule)]
            + [""] * (len(tableau.entetes) - 1)
        )
    utile = doc.width
    total = sum(tableau.largeurs)
    table = Table(donnees, colWidths=[utile * w / total for w in tableau.largeurs], repeatRows=1)
    table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#E8EEF0")),
                ("GRID", (0, 0), (-1, -1), 0.25, colors.HexColor("#B0B8BC")),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ]
        )
    )
    elements += [table, Spacer(1, 4 * mm), Paragraph(AVERTISSEMENT, styles["Italic"])]
    doc.build(elements)
    return tampon.getvalue()
