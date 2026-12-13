import { useState, type FormEvent } from 'react'
import { appel, ErreurApi, type Jetons } from '../api'
import { useSession, type Adhesion, type Utilisateur } from '../session'

interface Reponse {
  jetons: Jetons
  utilisateur: Utilisateur
  boutiques: Adhesion[]
}

/** W01 — Connexion, avec le code de double authentification des admins plateforme (SP-83). */
export function Connexion() {
  const session = useSession()
  const [telephone, setTelephone] = useState('')
  const [motDePasse, setMotDePasse] = useState('')
  const [code, setCode] = useState('')
  const [codeDemande, setCodeDemande] = useState(false)
  const [configuration, setConfiguration] = useState<{ secret: string; uri: string } | null>(null)
  const [aConfigurer, setAConfigurer] = useState(false)
  const [erreur, setErreur] = useState('')
  const [enCours, setEnCours] = useState(false)

  async function connecter(e: FormEvent) {
    e.preventDefault()
    setErreur('')
    setEnCours(true)
    try {
      const r = await appel<Reponse>('auth/connexion', {
        methode: 'POST',
        sansJeton: true,
        corps: { telephone, mot_de_passe: motDePasse, ...(code ? { code_mfa: code } : {}) },
      })
      session.connecter(r.utilisateur, r.boutiques, r.jetons)
    } catch (err) {
      if (err instanceof ErreurApi && err.code === 'mfa_requis') {
        setCodeDemande(true)
        setErreur(code ? 'Code incorrect ou expiré.' : '')
      } else if (err instanceof ErreurApi && err.code === 'mfa_a_configurer') {
        setAConfigurer(true)
      } else {
        setErreur(err instanceof ErreurApi ? err.message : 'Connexion impossible.')
      }
    } finally {
      setEnCours(false)
    }
  }

  async function configurer() {
    setErreur('')
    try {
      const r = await appel<{ secret: string; uri: string }>('auth/mfa/configuration', {
        methode: 'POST',
        sansJeton: true,
        corps: { telephone, mot_de_passe: motDePasse },
      })
      setConfiguration(r)
      setAConfigurer(false)
      setCodeDemande(true)
    } catch (err) {
      setErreur(err instanceof ErreurApi ? err.message : 'Configuration impossible.')
    }
  }

  return (
    <main className="page-connexion">
      <form onSubmit={connecter} className="carte formulaire" aria-labelledby="titre-connexion">
        <h1 id="titre-connexion">SuguPredict</h1>
        <p className="discret">Console du gérant, du comptable et du support.</p>
        <label>
          Téléphone
          <input
            name="telephone"
            type="tel"
            autoComplete="username"
            required
            value={telephone}
            onChange={(e) => setTelephone(e.target.value)}
            placeholder="76 12 34 56"
          />
        </label>
        <label>
          Mot de passe
          <input
            name="mot_de_passe"
            type="password"
            autoComplete="current-password"
            required
            value={motDePasse}
            onChange={(e) => setMotDePasse(e.target.value)}
          />
        </label>
        {configuration && (
          <div className="encadre">
            <p>
              Ajoutez ce compte dans votre application d'authentification (Google Authenticator,
              Aegis…), puis saisissez le code à 6 chiffres.
            </p>
            <p>
              Clé : <code data-testid="secret-mfa">{configuration.secret}</code>
            </p>
          </div>
        )}
        {codeDemande && (
          <label>
            Code de double authentification
            <input
              name="code_mfa"
              inputMode="numeric"
              autoComplete="one-time-code"
              pattern="\d{6}"
              maxLength={6}
              required
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))}
            />
          </label>
        )}
        {aConfigurer && (
          <div className="encadre">
            <p>La double authentification est obligatoire pour les admins plateforme.</p>
            <button type="button" onClick={configurer}>
              Configurer maintenant
            </button>
          </div>
        )}
        {erreur && (
          <p role="alert" className="alerte">
            {erreur}
          </p>
        )}
        <button type="submit" disabled={enCours}>
          {enCours ? 'Connexion…' : 'Se connecter'}
        </button>
      </form>
    </main>
  )
}
