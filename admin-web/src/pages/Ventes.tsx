import { useState } from 'react'
import { appel } from '../api'
import { Colonnes } from '../composants/Colonnes'
import { Avertissement, Chargement, ChoixPeriode, Chiffre, MessageErreur, periodeParDefaut } from '../composants/communs'
import { useDonnees } from '../composants/donnees'
import { date, fcfa, quantite } from '../format'

type Pas = 'jour' | 'semaine' | 'mois'

interface RapportVentes {
  series: { periode: string; nombre: number; total: number; remises: number }[]
  totaux: { ventes_nombre: number; ventes_total: number; remises: number; panier_moyen: number; benefice_estime: number }
  avertissement: string
}

interface LigneTop {
  produit: string
  nom: string
  unite: string
  quantite: string
  montant: number
}

interface Top {
  par_quantite: LigneTop[]
  par_montant: LigneTop[]
}

const LIBELLE_PAS: Record<Pas, string> = { jour: 'Jour', semaine: 'Semaine', mois: 'Mois' }

function etiquette(periode: string, pas: Pas): string {
  if (pas === 'mois') return periode.slice(5, 7) + '/' + periode.slice(0, 4)
  return (pas === 'semaine' ? 'sem. ' : '') + date(periode).slice(0, 5)
}

/** W03 — Ventes par jour, semaine ou mois, et les 10 produits les plus vendus (SP-71). */
export function Ventes() {
  const [periode, setPeriode] = useState(periodeParDefaut(30))
  const [pas, setPas] = useState<Pas>('jour')
  const cle = `${periode.du}|${periode.au}|${pas}`
  const ventes = useDonnees(
    () => appel<RapportVentes>('rapports/ventes', { parametres: { ...periode, pas } }),
    cle,
  )
  const top = useDonnees(() => appel<Top>('rapports/top-produits', { parametres: periode }), `${periode.du}|${periode.au}`)
  const v = ventes.donnees

  return (
    <section aria-labelledby="titre-ventes">
      <h1 id="titre-ventes">Ventes par période</h1>
      <div className="barre-filtres">
        <ChoixPeriode valeur={periode} changer={setPeriode} />
        <div className="raccourcis" role="group" aria-label="Regrouper par">
          {(Object.keys(LIBELLE_PAS) as Pas[]).map((p) => (
            <button key={p} type="button" className="secondaire" aria-pressed={pas === p} onClick={() => setPas(p)}>
              {LIBELLE_PAS[p]}
            </button>
          ))}
        </div>
      </div>
      <MessageErreur erreur={ventes.erreur} reessayer={ventes.recharger} />
      <Chargement actif={ventes.chargement && !v}>
        {v && (
          <>
            <div className="grille-chiffres">
              <Chiffre titre="Chiffre d'affaires" valeur={fcfa(v.totaux.ventes_total)} detail={`${v.totaux.ventes_nombre} vente(s)`} />
              <Chiffre titre="Panier moyen" valeur={fcfa(v.totaux.panier_moyen)} />
              <Chiffre titre="Remises" valeur={fcfa(v.totaux.remises)} />
              <Chiffre titre="Bénéfice estimé" valeur={fcfa(v.totaux.benefice_estime)} />
            </div>
            <Colonnes
              titre={`Chiffre d'affaires par ${LIBELLE_PAS[pas].toLowerCase()}`}
              formater={fcfa}
              points={v.series.map((s) => ({
                cle: s.periode,
                etiquette: etiquette(s.periode, pas),
                valeur: s.total,
                detail: `${s.nombre} vente(s)`,
              }))}
            />
          </>
        )}
      </Chargement>
      <MessageErreur erreur={top.erreur} reessayer={top.recharger} />
      {top.donnees && (
        <div className="deux-colonnes">
          <TableTop titre="10 produits les plus vendus en quantité" lignes={top.donnees.par_quantite} />
          <TableTop titre="10 produits les plus vendus en FCFA" lignes={top.donnees.par_montant} />
        </div>
      )}
      {v && <Avertissement texte={v.avertissement} />}
    </section>
  )
}

function TableTop({ titre, lignes }: { titre: string; lignes: LigneTop[] }) {
  return (
    <div>
      <h2>{titre}</h2>
      {lignes.length === 0 ? (
        <p className="discret">Aucune vente sur la période.</p>
      ) : (
        <table>
          <thead>
            <tr>
              <th scope="col">#</th>
              <th scope="col">Produit</th>
              <th scope="col" className="nombre">
                Quantité
              </th>
              <th scope="col" className="nombre">
                Montant
              </th>
            </tr>
          </thead>
          <tbody>
            {lignes.map((l, i) => (
              <tr key={l.produit}>
                <td>{i + 1}</td>
                <td>{l.nom}</td>
                <td className="nombre">
                  {quantite(l.quantite)} {l.unite}
                </td>
                <td className="nombre">{fcfa(l.montant)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  )
}
