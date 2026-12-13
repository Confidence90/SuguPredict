import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'
import { appel, ecrireJetons, quandSessionExpire, lireJetons, type Jetons } from './api'

export interface Utilisateur {
  id: string
  telephone: string
  nom_complet: string
  doit_changer_mot_de_passe: boolean
  est_admin_plateforme?: boolean
}

export interface Adhesion {
  boutique_id: string
  boutique_nom: string
  membre_id: string
  role: string
}

export interface Boutique {
  id: string
  nom: string
  statut: string
  fin_essai: string | null
}

export interface Espace {
  boutique: Boutique
  membre: { id: string; role: string }
  permissions: string[]
}

interface EtatSession {
  utilisateur: Utilisateur | null
  adhesions: Adhesion[]
  espace: Espace | null
}

interface ApiSession extends EtatSession {
  connecter(utilisateur: Utilisateur, adhesions: Adhesion[], jetons: Jetons): void
  choisirBoutique(boutiqueId: string): Promise<void>
  quitterBoutique(): void
  motDePasseChange(): void
  deconnecter(): Promise<void>
  peut(permission: string): boolean
}

const CLE = 'sugupredict.session'
const Contexte = createContext<ApiSession | null>(null)

function lire(): EtatSession {
  const brut = sessionStorage.getItem(CLE)
  if (!brut || !lireJetons()) return { utilisateur: null, adhesions: [], espace: null }
  return JSON.parse(brut) as EtatSession
}

export function FournisseurSession({ children }: { children: ReactNode }) {
  const [etat, setEtat] = useState<EtatSession>(lire)

  const changer = useCallback((nouvel: EtatSession) => {
    sessionStorage.setItem(CLE, JSON.stringify(nouvel))
    setEtat(nouvel)
  }, [])

  const oublier = useCallback(() => {
    ecrireJetons(null)
    sessionStorage.removeItem(CLE)
    setEtat({ utilisateur: null, adhesions: [], espace: null })
  }, [])

  useEffect(() => quandSessionExpire(oublier), [oublier])

  const api = useMemo<ApiSession>(
    () => ({
      ...etat,
      connecter(utilisateur, adhesions, jetons) {
        ecrireJetons(jetons)
        changer({ utilisateur, adhesions, espace: null })
      },
      async choisirBoutique(boutiqueId) {
        const r = await appel<{ jetons: Jetons; boutique: Boutique; membre: Espace['membre'] }>('auth/boutique', {
          methode: 'POST',
          corps: { boutique_id: boutiqueId },
        })
        const jetonsUtilisateur = lireJetons()
        ecrireJetons(r.jetons)
        try {
          const moi = await appel<{ permissions: string[] }>('moi')
          changer({ ...etat, espace: { boutique: r.boutique, membre: r.membre, permissions: moi.permissions } })
        } catch (e) {
          ecrireJetons(jetonsUtilisateur)
          throw e
        }
      },
      quitterBoutique() {
        changer({ ...etat, espace: null })
      },
      motDePasseChange() {
        if (etat.utilisateur) changer({ ...etat, utilisateur: { ...etat.utilisateur, doit_changer_mot_de_passe: false } })
      },
      async deconnecter() {
        const jetons = lireJetons()
        if (jetons) {
          await appel('auth/deconnexion', {
            methode: 'POST',
            corps: { rafraichissement: jetons.rafraichissement },
          }).catch(() => undefined)
        }
        oublier()
      },
      peut(permission) {
        return etat.espace?.permissions.includes(permission) ?? false
      },
    }),
    [etat, changer, oublier],
  )
  return <Contexte.Provider value={api}>{children}</Contexte.Provider>
}

export function useSession(): ApiSession {
  const s = useContext(Contexte)
  if (!s) throw new Error('FournisseurSession manquant')
  return s
}
