import { useState } from 'react'
import { ErreurApi } from '../api'
import { ROLES } from '../format'
import { useSession } from '../session'

/** Après la connexion : une boutique, ou l'espace plateforme pour un admin. */
export function ChoixEspace({ ouvrirPlateforme }: { ouvrirPlateforme: () => void }) {
  const session = useSession()
  const [erreur, setErreur] = useState('')
  const consoles = session.adhesions.filter((a) => a.role === 'gerant' || a.role === 'comptable')
  const autres = session.adhesions.filter((a) => !consoles.includes(a))

  async function choisir(id: string) {
    setErreur('')
    try {
      await session.choisirBoutique(id)
    } catch (e) {
      setErreur(e instanceof ErreurApi ? e.message : 'Accès impossible.')
    }
  }

  return (
    <main className="page-connexion">
      <div className="carte">
        <h1>Bonjour {session.utilisateur?.nom_complet}</h1>
        {session.utilisateur?.est_admin_plateforme && (
          <button type="button" onClick={ouvrirPlateforme}>
            Espace plateforme
          </button>
        )}
        {consoles.length > 0 && <h2>Vos boutiques</h2>}
        <ul className="liste-choix">
          {consoles.map((a) => (
            <li key={a.boutique_id}>
              <button type="button" className="secondaire" onClick={() => choisir(a.boutique_id)}>
                {a.boutique_nom} <span className="discret">· {ROLES[a.role]}</span>
              </button>
            </li>
          ))}
        </ul>
        {autres.length > 0 && (
          <p className="discret">
            La console est réservée aux gérants et aux comptables. Pour{' '}
            {autres.map((a) => a.boutique_nom).join(', ')}, utilisez l'application mobile.
          </p>
        )}
        {consoles.length === 0 && !session.utilisateur?.est_admin_plateforme && autres.length === 0 && (
          <p>Aucune boutique pour ce compte. Créez-la depuis l'application mobile.</p>
        )}
        {erreur && (
          <p role="alert" className="alerte">
            {erreur}
          </p>
        )}
        <button type="button" className="lien" onClick={() => session.deconnecter()}>
          Se déconnecter
        </button>
      </div>
    </main>
  )
}
