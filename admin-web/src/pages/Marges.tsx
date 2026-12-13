import { useState } from 'react'
import { appel } from '../api'
import { Avertissement, Chargement, ChoixPeriode, Chiffre, MessageErreur, periodeParDefaut } from '../composants/communs'
import { useDonnees } from '../composants/donnees'
import { fcfa, quantite } from '../format'

interface Marges {
  produits: { produit: string; nom: string; unite: string; quantite: string; montant: number; cout: number; marge: number; taux: number | null }[]
  totaux: { ventes_total: number; marge_brute: number; remises: number; depenses: number; benefice_estime: number }
  avertissement: string
}

/** Marge estimée par produit, en FCFA et en pourcentage (SP-72). */
export function Marges() {
  const [periode, setPeriode] = useState(periodeParDefaut(30))
  const { donnees: m, erreur, chargement, recharger } = useDonnees(
    () => appel<Marges>('rapports/marges', { parametres: periode }),
    `${periode.du}|${periode.au}`,
  )
  return (
    <section aria-labelledby="titre-marges">
      <h1 id="titre-marges">Marges par produit</h1>
      <ChoixPeriode valeur={periode} changer={setPeriode} />
      <MessageErreur erreur={erreur} reessayer={recharger} />
      <Chargement actif={chargement && !m}>
        {m && (
          <>
            <div className="grille-chiffres">
              <Chiffre titre="Marge brute" valeur={fcfa(m.totaux.marge_brute)} />
              <Chiffre titre="Remises" valeur={fcfa(m.totaux.remises)} />
              <Chiffre titre="Dépenses" valeur={fcfa(m.totaux.depenses)} />
              <Chiffre titre="Bénéfice estimé" valeur={fcfa(m.totaux.benefice_estime)} />
            </div>
            <table>
              <thead>
                <tr>
                  <th scope="col">Produit</th>
                  <th scope="col" className="nombre">Quantité</th>
                  <th scope="col" className="nombre">Ventes</th>
                  <th scope="col" className="nombre">Coût d'achat</th>
                  <th scope="col" className="nombre">Marge</th>
                  <th scope="col" className="nombre">Taux</th>
                </tr>
              </thead>
              <tbody>
                {m.produits.map((p) => (
                  <tr key={p.produit}>
                    <td>{p.nom}</td>
                    <td className="nombre">{quantite(p.quantite)} {p.unite}</td>
                    <td className="nombre">{fcfa(p.montant)}</td>
                    <td className="nombre">{fcfa(p.cout)}</td>
                    <td className="nombre">{fcfa(p.marge)}</td>
                    <td className="nombre">{p.taux === null ? '—' : `${String(p.taux).replace('.', ',')} %`}</td>
                  </tr>
                ))}
                {m.produits.length === 0 && (
                  <tr>
                    <td colSpan={6} className="discret">Aucune vente sur la période.</td>
                  </tr>
                )}
              </tbody>
            </table>
            <Avertissement texte={m.avertissement} />
          </>
        )}
      </Chargement>
    </section>
  )
}
