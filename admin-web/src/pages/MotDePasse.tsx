import { useState, type FormEvent } from 'react'
import { appel, ecrireJetons, ErreurApi, type Jetons } from '../api'
import { useSession } from '../session'

/** Imposé après un mot de passe provisoire (création par le gérant ou réinitialisation). */
export function MotDePasse({ apresChangement }: { apresChangement: () => void }) {
  const session = useSession()
  const [ancien, setAncien] = useState('')
  const [nouveau, setNouveau] = useState('')
  const [confirmation, setConfirmation] = useState('')
  const [erreur, setErreur] = useState('')

  async function envoyer(e: FormEvent) {
    e.preventDefault()
    setErreur('')
    if (nouveau !== confirmation) {
      setErreur('Les deux mots de passe ne correspondent pas.')
      return
    }
    try {
      const jetons = await appel<Jetons>('auth/mot-de-passe', {
        methode: 'POST',
        corps: { ancien_mot_de_passe: ancien, nouveau_mot_de_passe: nouveau },
      })
      ecrireJetons(jetons)
      apresChangement()
    } catch (err) {
      setErreur(err instanceof ErreurApi ? err.message : 'Changement impossible.')
    }
  }

  return (
    <main className="page-connexion">
      <form className="carte formulaire" onSubmit={envoyer}>
        <h1>Nouveau mot de passe</h1>
        <p className="discret">
          {session.utilisateur?.nom_complet}, votre mot de passe est provisoire : choisissez-en un nouveau.
        </p>
        <label>
          Mot de passe provisoire
          <input type="password" autoComplete="current-password" value={ancien} onChange={(e) => setAncien(e.target.value)} required />
        </label>
        <label>
          Nouveau mot de passe
          <input type="password" autoComplete="new-password" minLength={8} value={nouveau} onChange={(e) => setNouveau(e.target.value)} required />
        </label>
        <label>
          Confirmer
          <input type="password" autoComplete="new-password" value={confirmation} onChange={(e) => setConfirmation(e.target.value)} required />
        </label>
        {erreur && (
          <p role="alert" className="alerte">
            {erreur}
          </p>
        )}
        <button type="submit">Enregistrer</button>
        <button type="button" className="lien" onClick={() => void session.deconnecter()}>
          Se déconnecter
        </button>
      </form>
    </main>
  )
}
