import { useState } from 'react'
import type { ReactNode } from 'react'
import { ErreurApi } from '../api'
import { decaler, jourIso } from '../format'

export const AVERTISSEMENT = 'Estimation de gestion, pas une comptabilité certifiée.'

export function Avertissement({ texte = AVERTISSEMENT }: { texte?: string }) {
  return <p className="avertissement">{texte}</p>
}

export function MessageErreur({ erreur, reessayer }: { erreur: ErreurApi | null; reessayer?: () => void }) {
  if (!erreur) return null
  return (
    <div role="alert" className="alerte">
      <span>{erreur.message}</span>
      {reessayer && (
        <button type="button" className="secondaire" onClick={reessayer}>
          Réessayer
        </button>
      )}
    </div>
  )
}

export function Chargement({ actif, children }: { actif: boolean; children?: ReactNode }) {
  return actif ? <p aria-live="polite" className="discret">Chargement…</p> : <>{children}</>
}

export type Periode = {
  du: string
  au: string
}

export function periodeParDefaut(jours = 30, aujourdHui = new Date()): Periode {
  const au = jourIso(aujourdHui)
  return { du: decaler(au, -(jours - 1)), au }
}

/** Dates de début et de fin, avec des raccourcis 7 j / 30 j / mois en cours. */
export function ChoixPeriode({ valeur, changer }: { valeur: Periode; changer: (p: Periode) => void }) {
  const [aujourdHui] = useState(() => jourIso(new Date()))
  const raccourcis: [string, Periode][] = [
    ["Aujourd'hui", { du: aujourdHui, au: aujourdHui }],
    ['7 jours', { du: decaler(aujourdHui, -6), au: aujourdHui }],
    ['30 jours', { du: decaler(aujourdHui, -29), au: aujourdHui }],
    ['Ce mois', { du: `${aujourdHui.slice(0, 8)}01`, au: aujourdHui }],
  ]
  return (
    <div className="filtres">
      <label>
        Du
        <input type="date" value={valeur.du} max={valeur.au} onChange={(e) => e.target.value && changer({ ...valeur, du: e.target.value })} />
      </label>
      <label>
        Au
        <input type="date" value={valeur.au} min={valeur.du} onChange={(e) => e.target.value && changer({ ...valeur, au: e.target.value })} />
      </label>
      <div className="raccourcis" role="group" aria-label="Périodes rapides">
        {raccourcis.map(([nom, p]) => (
          <button
            key={nom}
            type="button"
            className="secondaire"
            aria-pressed={p.du === valeur.du && p.au === valeur.au}
            onClick={() => changer(p)}
          >
            {nom}
          </button>
        ))}
      </div>
    </div>
  )
}

export function Chiffre({ titre, valeur, detail }: { titre: string; valeur: string; detail?: string }) {
  return (
    <div className="chiffre">
      <span className="discret">{titre}</span>
      <strong>{valeur}</strong>
      {detail && <span className="discret">{detail}</span>}
    </div>
  )
}
