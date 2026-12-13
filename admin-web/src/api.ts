/** Client de l'API SuguPredict : jetons en sessionStorage, rafraîchissement automatique. */

export const BASE = import.meta.env.VITE_API_URL ?? '/api/v1'

export interface Jetons {
  acces: string
  rafraichissement: string
}

export class ErreurApi extends Error {
  readonly code: string
  readonly statut: number
  readonly champs: Record<string, unknown>

  constructor(statut: number, code: string, message: string, champs: Record<string, unknown> = {}) {
    super(message)
    this.statut = statut
    this.code = code
    this.champs = champs
  }
}

const CLE = 'sugupredict.jetons'

export function lireJetons(): Jetons | null {
  const brut = sessionStorage.getItem(CLE)
  return brut ? (JSON.parse(brut) as Jetons) : null
}

export function ecrireJetons(jetons: Jetons | null) {
  if (jetons) sessionStorage.setItem(CLE, JSON.stringify(jetons))
  else sessionStorage.removeItem(CLE)
}

/** Appelé quand la session est perdue (rafraîchissement refusé). */
let surExpiration: () => void = () => {}
export function quandSessionExpire(rappel: () => void) {
  surExpiration = rappel
}

async function lireErreur(r: Response): Promise<ErreurApi> {
  try {
    const corps = await r.json()
    return new ErreurApi(r.status, corps.code ?? 'erreur', corps.message ?? 'Erreur du serveur.', corps.champs ?? {})
  } catch {
    return new ErreurApi(r.status, 'erreur', `Erreur du serveur (${r.status}).`)
  }
}

let rafraichissementEnCours: Promise<boolean> | null = null

async function rafraichir(): Promise<boolean> {
  const jetons = lireJetons()
  if (!jetons) return false
  rafraichissementEnCours ??= (async () => {
    try {
      const r = await fetch(`${BASE}/auth/rafraichir`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ rafraichissement: jetons.rafraichissement }),
      })
      if (!r.ok) return false
      const { acces } = (await r.json()) as { acces: string }
      ecrireJetons({ ...jetons, acces })
      return true
    } catch {
      return false
    } finally {
      rafraichissementEnCours = null
    }
  })()
  return rafraichissementEnCours
}

export interface Options {
  methode?: 'GET' | 'POST' | 'PATCH'
  corps?: unknown
  /** Envoi multipart (fichier) : le navigateur pose lui-même l'en-tête Content-Type. */
  formulaire?: FormData
  parametres?: Record<string, string | number | undefined | null>
  sansJeton?: boolean
}

function url(chemin: string, parametres?: Options['parametres']): string {
  const p = new URLSearchParams()
  for (const [k, v] of Object.entries(parametres ?? {})) {
    if (v !== undefined && v !== null && v !== '') p.set(k, String(v))
  }
  const q = p.toString()
  return `${BASE}/${chemin}${q ? `?${q}` : ''}`
}

async function envoyer(chemin: string, options: Options, essai = 0): Promise<Response> {
  const jetons = options.sansJeton ? null : lireJetons()
  let r: Response
  try {
    r = await fetch(url(chemin, options.parametres), {
      method: options.methode ?? 'GET',
      headers: {
        ...(options.corps !== undefined && !options.formulaire ? { 'Content-Type': 'application/json' } : {}),
        ...(jetons ? { Authorization: `Bearer ${jetons.acces}` } : {}),
      },
      body: options.formulaire ?? (options.corps !== undefined ? JSON.stringify(options.corps) : undefined),
    })
  } catch {
    throw new ErreurApi(0, 'reseau', 'Serveur injoignable. Vérifiez la connexion.')
  }
  if (r.status === 401 && jetons && essai === 0) {
    const erreur = await lireErreur(r.clone())
    // Membre désactivé ou boutique suspendue : un nouveau jeton n'y changerait rien.
    if (!['membre_inactif', 'boutique_suspendue'].includes(erreur.code) && (await rafraichir())) {
      return envoyer(chemin, options, 1)
    }
    ecrireJetons(null)
    surExpiration()
    throw erreur
  }
  if (!r.ok) throw await lireErreur(r)
  return r
}

export async function appel<T>(chemin: string, options: Options = {}): Promise<T> {
  const r = await envoyer(chemin, options)
  if (r.status === 204) return undefined as T
  return (await r.json()) as T
}

/** Télécharge un fichier (export CSV / PDF) avec le jeton, puis le propose à l'enregistrement. */
export async function telecharger(chemin: string, parametres?: Options['parametres']): Promise<string> {
  const r = await envoyer(chemin, { parametres })
  const nom = /filename="([^"]+)"/.exec(r.headers.get('Content-Disposition') ?? '')?.[1] ?? chemin
  const lien = document.createElement('a')
  lien.href = URL.createObjectURL(await r.blob())
  lien.download = nom
  document.body.appendChild(lien)
  lien.click()
  lien.remove()
  setTimeout(() => URL.revokeObjectURL(lien.href), 1000)
  return nom
}
