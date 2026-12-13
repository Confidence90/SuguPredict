import { useCallback, useEffect, useState } from 'react'
import { ErreurApi } from '../api'

export interface Etat<T> {
  donnees: T | null
  erreur: ErreurApi | null
  chargement: boolean
  recharger: () => void
}

/** Charge une ressource à chaque changement de `cle` ; garde la dernière réponse valide. */
export function useDonnees<T>(charger: () => Promise<T>, cle: string): Etat<T> {
  const [donnees, setDonnees] = useState<T | null>(null)
  const [erreur, setErreur] = useState<ErreurApi | null>(null)
  const [chargement, setChargement] = useState(true)
  const [tour, setTour] = useState(0)

  useEffect(() => {
    let actif = true
    setChargement(true)
    charger()
      .then((d) => {
        if (!actif) return
        setDonnees(d)
        setErreur(null)
      })
      .catch((e: unknown) => {
        if (!actif) return
        setErreur(e instanceof ErreurApi ? e : new ErreurApi(0, 'erreur', String(e)))
      })
      .finally(() => actif && setChargement(false))
    return () => {
      actif = false
    }
    // `charger` change à chaque rendu ; `cle` résume ses paramètres.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [cle, tour])

  const recharger = useCallback(() => setTour((t) => t + 1), [])
  return { donnees, erreur, chargement, recharger }
}
