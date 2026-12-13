import { useState, type FormEvent } from 'react'
import { appel, ErreurApi, telecharger } from '../api'

interface Resultat {
  essai: boolean
  importes: number
  erreurs: { ligne: number; nom: string; motif: string }[]
  categories_creees: string[]
}

/** SP-23 — Import du catalogue depuis un fichier CSV : essai d'abord, puis import. */
export function ImportCatalogue() {
  const [fichier, setFichier] = useState<File | null>(null)
  const [resultat, setResultat] = useState<Resultat | null>(null)
  const [erreur, setErreur] = useState('')
  const [enCours, setEnCours] = useState(false)

  async function envoyer(essai: boolean) {
    if (!fichier) return
    setErreur('')
    setEnCours(true)
    try {
      const formulaire = new FormData()
      formulaire.append('fichier', fichier)
      setResultat(
        await appel<Resultat>('produits/import', {
          methode: 'POST',
          formulaire,
          parametres: { essai: essai ? 1 : undefined },
        }),
      )
    } catch (e) {
      setResultat(null)
      setErreur(e instanceof ErreurApi ? e.message : 'Import impossible.')
    } finally {
      setEnCours(false)
    }
  }

  function verifier(e: FormEvent) {
    e.preventDefault()
    void envoyer(true)
  }

  return (
    <section aria-labelledby="titre-import">
      <h1 id="titre-import">Importer le catalogue</h1>
      <ol className="etapes">
        <li>
          Téléchargez le{' '}
          <button type="button" className="lien" onClick={() => void telecharger('produits/import/modele.csv')}>
            modèle CSV
          </button>{' '}
          et remplissez-le dans Excel : une ligne par produit. Nom, unité et prix de vente sont obligatoires.
        </li>
        <li>Enregistrez-le en CSV, puis vérifiez-le ici : rien n'est encore enregistré.</li>
        <li>Si le résultat vous convient, importez. Les lignes en erreur sont ignorées : corrigez-les et réimportez-les.</li>
      </ol>
      <form className="formulaire-ligne" onSubmit={verifier}>
        <label>
          Fichier CSV
          <input
            type="file"
            accept=".csv,text/csv"
            onChange={(e) => {
              setFichier(e.target.files?.[0] ?? null)
              setResultat(null)
            }}
          />
        </label>
        <button type="submit" disabled={!fichier || enCours}>
          Vérifier
        </button>
      </form>
      {erreur && (
        <p role="alert" className="alerte">
          {erreur}
        </p>
      )}
      {resultat && (
        <div role="status" className="panneau">
          <h2>{resultat.essai ? 'Résultat de la vérification' : 'Import terminé'}</h2>
          <p>
            <strong>{resultat.importes}</strong> produit(s) {resultat.essai ? 'prêt(s) à importer' : 'ajouté(s)'}
            {resultat.erreurs.length > 0 && (
              <>
                , <strong>{resultat.erreurs.length}</strong> ligne(s) en erreur
              </>
            )}
            .
          </p>
          {resultat.categories_creees.length > 0 && (
            <p className="discret">Nouvelles catégories : {resultat.categories_creees.join(', ')}.</p>
          )}
          {resultat.erreurs.length > 0 && (
            <table>
              <thead>
                <tr>
                  <th scope="col" className="nombre">Ligne</th>
                  <th scope="col">Produit</th>
                  <th scope="col">Motif</th>
                </tr>
              </thead>
              <tbody>
                {resultat.erreurs.map((e) => (
                  <tr key={e.ligne}>
                    <td className="nombre">{e.ligne}</td>
                    <td>{e.nom || '—'}</td>
                    <td>{e.motif}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
          {resultat.essai && resultat.importes > 0 && (
            <div className="actions">
              <button type="button" disabled={enCours} onClick={() => void envoyer(false)}>
                Importer {resultat.importes} produit(s)
              </button>
            </div>
          )}
        </div>
      )}
    </section>
  )
}
