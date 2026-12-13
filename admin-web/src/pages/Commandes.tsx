import { useState } from 'react'
import { appel } from '../api'
import { Avertissement, Chargement, Chiffre, MessageErreur } from '../composants/communs'
import { useDonnees } from '../composants/donnees'
import { fcfa, quantite } from '../format'

interface Ligne {
  produit: string
  nom: string
  unite: string
  quantite: string
  demande_jour: string
  jours_restants: number | null
  fournisseur: string | null
  delai_jours: number
  a_commander: string
  cout_estime: number
  statut: 'rupture' | 'urgent' | 'a_prevoir' | 'suffisant'
  confiance: 'normale' | 'faible'
}

interface Prevision {
  jour: string
  couverture_jours: number
  methode: string
  produits: Ligne[]
  resume: { a_commander: number; ruptures: number; cout_estime: number }
  avertissement: string
}

const STATUTS: Record<Ligne['statut'], string> = {
  rupture: 'Rupture',
  urgent: 'Urgent',
  a_prevoir: 'À prévoir',
  suffisant: 'Suffisant',
}

const COUVERTURES = [7, 14, 30]

/** Prévision de réapprovisionnement : quoi commander, combien, avant quand. */
export function Commandes() {
  const [couverture, setCouverture] = useState(7)
  const [tout, setTout] = useState(false)
  const { donnees: p, erreur, chargement, recharger } = useDonnees(
    () => appel<Prevision>('rapports/reapprovisionnement', { parametres: { couverture } }),
    String(couverture),
  )
  const lignes = p ? (tout ? p.produits : p.produits.filter((l) => l.statut !== 'suffisant')) : []

  return (
    <section aria-labelledby="titre-commandes">
      <h1 id="titre-commandes">À commander</h1>
      <div className="barre-filtres">
        <div role="group" aria-label="Couverture" className="raccourcis">
          {COUVERTURES.map((c) => (
            <button
              key={c}
              type="button"
              className="secondaire"
              aria-pressed={couverture === c}
              onClick={() => setCouverture(c)}
            >
              {c} jours
            </button>
          ))}
        </div>
        <label className="case">
          <input type="checkbox" checked={tout} onChange={(e) => setTout(e.target.checked)} />
          Montrer aussi les produits suffisants
        </label>
      </div>
      <MessageErreur erreur={erreur} reessayer={recharger} />
      <Chargement actif={chargement && !p}>
        {p && (
          <>
            <div className="grille-chiffres">
              <Chiffre titre="Produits à commander" valeur={String(p.resume.a_commander)} />
              <Chiffre titre="En rupture" valeur={String(p.resume.ruptures)} />
              <Chiffre
                titre="Coût estimé"
                valeur={fcfa(p.resume.cout_estime)}
                detail="au prix d'achat moyen"
              />
            </div>
            <p className="discret">{p.methode}</p>
            <table>
              <thead>
                <tr>
                  <th scope="col">Produit</th>
                  <th scope="col">État</th>
                  <th scope="col" className="nombre">En stock</th>
                  <th scope="col" className="nombre">Vendu / jour</th>
                  <th scope="col" className="nombre">Jours restants</th>
                  <th scope="col">Fournisseur</th>
                  <th scope="col" className="nombre">À commander</th>
                  <th scope="col" className="nombre">Coût</th>
                </tr>
              </thead>
              <tbody>
                {lignes.map((l) => (
                  <tr key={l.produit}>
                    <td>
                      {l.nom}
                      {l.confiance === 'faible' && <div className="discret">Peu d'historique : à vérifier</div>}
                    </td>
                    <td>
                      <span className={`pastille ${l.statut}`}>{STATUTS[l.statut]}</span>
                    </td>
                    <td className="nombre">
                      {quantite(l.quantite)} {l.unite}
                    </td>
                    <td className="nombre">{quantite(l.demande_jour)}</td>
                    <td className="nombre">{l.jours_restants === null ? '—' : String(l.jours_restants).replace('.', ',')}</td>
                    <td>
                      {l.fournisseur ?? <span className="discret">inconnu</span>}
                      <div className="discret">livre en {l.delai_jours} j</div>
                    </td>
                    <td className="nombre">
                      <strong>
                        {quantite(l.a_commander)} {l.unite}
                      </strong>
                    </td>
                    <td className="nombre">{fcfa(l.cout_estime)}</td>
                  </tr>
                ))}
                {lignes.length === 0 && (
                  <tr>
                    <td colSpan={8} className="discret">
                      Rien à commander pour {couverture} jours de vente.
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
            <Avertissement texte={p.avertissement} />
          </>
        )}
      </Chargement>
    </section>
  )
}
