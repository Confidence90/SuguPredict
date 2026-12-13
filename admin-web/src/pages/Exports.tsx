import { useState } from 'react'
import { ErreurApi, telecharger } from '../api'
import { Avertissement, ChoixPeriode, periodeParDefaut } from '../composants/communs'

const JEUX = [
  ['ventes', 'Ventes', 'Une ligne par vente : caissier, client, remise, modes de règlement, crédit, statut.'],
  ['stock', 'Stock', "État au moment de l'export : quantités, seuils, valeur au prix d'achat moyen."],
  ['depenses', 'Dépenses', 'Dépenses de la période par catégorie, avec leur auteur.'],
] as const

/** W04 — Exports CSV (Excel) et PDF (SP-73). */
export function Exports() {
  const [periode, setPeriode] = useState(periodeParDefaut(30))
  const [message, setMessage] = useState('')
  const [erreur, setErreur] = useState('')
  const [enCours, setEnCours] = useState('')

  async function exporter(jeu: string, extension: 'csv' | 'pdf') {
    setMessage('')
    setErreur('')
    setEnCours(`${jeu}.${extension}`)
    try {
      const nom = await telecharger(`exports/${jeu}.${extension}`, periode)
      setMessage(`${nom} téléchargé.`)
    } catch (e) {
      setErreur(e instanceof ErreurApi ? e.message : 'Export impossible.')
    } finally {
      setEnCours('')
    }
  }

  return (
    <section aria-labelledby="titre-exports">
      <h1 id="titre-exports">Exports</h1>
      <ChoixPeriode valeur={periode} changer={setPeriode} />
      <div className="cartes">
        {JEUX.map(([jeu, titre, description]) => (
          <div key={jeu} className="carte">
            <h2>{titre}</h2>
            <p className="discret">{description}</p>
            <div className="actions">
              {(['csv', 'pdf'] as const).map((ext) => (
                <button
                  key={ext}
                  type="button"
                  className={ext === 'csv' ? undefined : 'secondaire'}
                  disabled={enCours !== ''}
                  onClick={() => exporter(jeu, ext)}
                >
                  {enCours === `${jeu}.${ext}` ? 'Préparation…' : ext === 'csv' ? 'CSV (Excel)' : 'PDF'}
                </button>
              ))}
            </div>
          </div>
        ))}
      </div>
      <p aria-live="polite">{message}</p>
      {erreur && (
        <p role="alert" className="alerte">
          {erreur}
        </p>
      )}
      <Avertissement texte="Chaque export porte la mention : estimation de gestion, pas une comptabilité certifiée." />
    </section>
  )
}
