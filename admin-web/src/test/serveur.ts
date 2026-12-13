import { vi } from 'vitest'

export interface Requete {
  methode: string
  chemin: string
  parametres: URLSearchParams
  corps: unknown
  autorisation: string | null
  estFormulaire: boolean
}

/** Réponse avec un statut HTTP choisi (sinon 200 avec la valeur telle quelle). */
export class Http {
  readonly statut: number
  readonly corps?: unknown
  constructor(statut: number, corps?: unknown) {
    this.statut = statut
    this.corps = corps
  }
}

export const erreur = (statut: number, code: string, message = code) => new Http(statut, { code, message })

type Reponse = unknown
export type Gestionnaire = (r: Requete) => Reponse

/** Faux serveur : une table « MÉTHODE chemin » → réponse ; garde la trace des requêtes. */
export function fauxServeur(routes: Record<string, Gestionnaire | Reponse>) {
  const requetes: Requete[] = []
  const fetchMock = vi.fn(async (entree: RequestInfo | URL, init?: RequestInit) => {
    const u = new URL(String(entree), 'http://console.test')
    const requete: Requete = {
      methode: init?.method ?? 'GET',
      chemin: u.pathname.replace(/^\/api\/v1\//, ''),
      parametres: u.searchParams,
      corps: init?.body && !(init.body instanceof FormData) ? JSON.parse(String(init.body)) : undefined,
      estFormulaire: init?.body instanceof FormData,
      autorisation: new Headers(init?.headers).get('Authorization'),
    }
    requetes.push(requete)
    const route = routes[`${requete.methode} ${requete.chemin}`]
    if (route === undefined) {
      return new Response(JSON.stringify({ code: 'introuvable', message: `Pas de route ${requete.chemin}` }), { status: 404 })
    }
    const brut = typeof route === 'function' ? (route as Gestionnaire)(requete) : route
    const { statut, corps } = brut instanceof Http ? brut : { statut: 200, corps: brut }
    return new Response(corps === undefined ? null : JSON.stringify(corps), {
      status: statut,
      headers: { 'Content-Type': 'application/json' },
    })
  })
  vi.stubGlobal('fetch', fetchMock)
  return { requetes, fetchMock }
}

export const JETONS = { acces: 'acces-1', rafraichissement: 'rafraichissement-1' }

export const GERANT = {
  id: 'u1',
  telephone: '+22370000001',
  nom_complet: 'Awa Traoré',
  doit_changer_mot_de_passe: false,
}

export const RESUME = {
  ventes_nombre: 3,
  ventes_total: 15000,
  ventes_credit: 3000,
  remises: 0,
  panier_moyen: 5000,
  marge_brute: 6000,
  depenses: 1000,
  benefice_estime: 5000,
}

export const TABLEAU = {
  jour: '2026-12-13',
  aujourd_hui: RESUME,
  hier: { ...RESUME, ventes_total: 10000 },
  sept_jours: Array.from({ length: 7 }, (_, i) => ({ periode: `2026-12-${String(7 + i).padStart(2, '0')}`, nombre: i, total: i * 1000 })),
  top_produits: [{ produit: 'p1', nom: 'Riz 25 kg', unite: 'sac', quantite: '2', montant: 30000 }],
  stock: { sous_seuil: 1, alertes: [{ produit: 'p2', nom: 'Huile', unite: 'L', quantite: '1', seuil_minimum: '5' }], valeur_totale: 250000 },
  dettes: { total: 3000, debiteurs: 1 },
  caisse: { solde_theorique: 11000, cloturee: false, ecart: null },
  avertissement: 'Estimation de gestion, pas une comptabilité certifiée.',
}
