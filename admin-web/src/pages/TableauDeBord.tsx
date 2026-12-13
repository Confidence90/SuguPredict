import { appel } from '../api'
import { Colonnes } from '../composants/Colonnes'
import { Avertissement, Chargement, Chiffre, MessageErreur } from '../composants/communs'
import { useDonnees } from '../composants/donnees'
import { date, fcfa, jourCourt, quantite } from '../format'

interface Resume {
  ventes_nombre: number
  ventes_total: number
  remises: number
  panier_moyen: number
  marge_brute: number
  depenses: number
  benefice_estime: number
}

export interface Tableau {
  jour: string
  aujourd_hui: Resume
  hier: Resume
  sept_jours: { periode: string; nombre: number; total: number }[]
  top_produits: { produit: string; nom: string; unite: string; quantite: string; montant: number }[]
  stock: {
    sous_seuil: number
    alertes: { produit: string; nom: string; unite: string; quantite: string; seuil_minimum: string }[]
    valeur_totale: number
  }
  dettes: { total: number; debiteurs: number }
  caisse: { solde_theorique: number; cloturee: boolean; ecart: number | null }
  avertissement: string
}

function variation(a: number, b: number): string | undefined {
  if (b === 0) return undefined
  const v = Math.round(((a - b) * 100) / b)
  return `${v >= 0 ? '+' : ''}${v} % par rapport à hier`
}

/** W02 — Tableau de bord du jour (SP-70). */
export function TableauDeBord() {
  const { donnees: t, erreur, chargement, recharger } = useDonnees(() => appel<Tableau>('rapports/tableau-de-bord'), 'tdb')
  return (
    <section aria-labelledby="titre-tdb">
      <div className="entete">
        <h1 id="titre-tdb">Tableau de bord{t ? ` du ${date(t.jour)}` : ''}</h1>
        <button type="button" className="secondaire" onClick={recharger}>
          Actualiser
        </button>
      </div>
      <MessageErreur erreur={erreur} reessayer={recharger} />
      <Chargement actif={chargement && !t}>
        {t && (
          <>
            <div className="grille-chiffres">
              <Chiffre
                titre="Ventes du jour"
                valeur={fcfa(t.aujourd_hui.ventes_total)}
                detail={variation(t.aujourd_hui.ventes_total, t.hier.ventes_total) ?? `${t.aujourd_hui.ventes_nombre} vente(s)`}
              />
              <Chiffre
                titre="Bénéfice estimé"
                valeur={fcfa(t.aujourd_hui.benefice_estime)}
                detail={`Marge ${fcfa(t.aujourd_hui.marge_brute)} − dépenses ${fcfa(t.aujourd_hui.depenses)}`}
              />
              <Chiffre titre="Produits sous le seuil" valeur={String(t.stock.sous_seuil)} detail={`Stock : ${fcfa(t.stock.valeur_totale)}`} />
              <Chiffre titre="Dettes clients" valeur={fcfa(t.dettes.total)} detail={`${t.dettes.debiteurs} débiteur(s)`} />
            </div>
            <Colonnes
              titre="Ventes des 7 derniers jours"
              formater={fcfa}
              points={t.sept_jours.map((p) => ({
                cle: p.periode,
                etiquette: `${jourCourt(p.periode)} ${date(p.periode).slice(0, 5)}`,
                valeur: p.total,
                detail: `${p.nombre} vente(s)`,
              }))}
            />
            <div className="deux-colonnes">
              <div>
                <h2>Meilleures ventes du jour</h2>
                {t.top_produits.length === 0 ? (
                  <p className="discret">Aucune vente aujourd'hui.</p>
                ) : (
                  <table>
                    <tbody>
                      {t.top_produits.map((p) => (
                        <tr key={p.produit}>
                          <td>{p.nom}</td>
                          <td className="nombre">
                            {quantite(p.quantite)} {p.unite}
                          </td>
                          <td className="nombre">{fcfa(p.montant)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                )}
              </div>
              <div>
                <h2>À commander</h2>
                {t.stock.alertes.length === 0 ? (
                  <p className="discret">Aucun produit sous le seuil.</p>
                ) : (
                  <table>
                    <thead>
                      <tr>
                        <th scope="col">Produit</th>
                        <th scope="col" className="nombre">
                          Stock / seuil
                        </th>
                      </tr>
                    </thead>
                    <tbody>
                      {t.stock.alertes.map((a) => (
                        <tr key={a.produit}>
                          <td>{a.nom}</td>
                          <td className="nombre">
                            {quantite(a.quantite)} / {quantite(a.seuil_minimum)} {a.unite}
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                )}
                <p>
                  Caisse :{' '}
                  {t.caisse.cloturee
                    ? `clôturée, écart ${fcfa(t.caisse.ecart ?? 0)}`
                    : `pas encore clôturée (solde théorique ${fcfa(t.caisse.solde_theorique)})`}
                </p>
              </div>
            </div>
            <Avertissement texte={t.avertissement} />
          </>
        )}
      </Chargement>
    </section>
  )
}
