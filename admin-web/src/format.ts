const ESPACE = ' '

/** « 12 500 FCFA » : montants entiers (ADR-004). */
export function fcfa(montant: number): string {
  const signe = montant < 0 ? '-' : ''
  const chiffres = Math.abs(Math.round(montant)).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ESPACE)
  return `${signe}${chiffres}${ESPACE}FCFA`
}

/** « 7 » ou « 2,5 » depuis « 7.000 » ou « 2.500 ». */
export function quantite(texte: string): string {
  const n = Number(texte)
  return Number.isInteger(n) ? String(n) : String(n).replace('.', ',')
}

/** AAAA-MM-JJ en heure locale. */
export function jourIso(d: Date): string {
  const z = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${z(d.getMonth() + 1)}-${z(d.getDate())}`
}

export function decaler(jour: string, jours: number): string {
  const [a, m, j] = jour.split('-').map(Number)
  return jourIso(new Date(a, m - 1, j + jours))
}

/** « 13/12/2026 » depuis « 2026-12-13 » ou une date ISO complète (heure de Bamako = UTC). */
export function date(texte: string): string {
  const [a, m, j] = texte.slice(0, 10).split('-')
  return `${j}/${m}/${a}`
}

export function dateHeure(texte: string): string {
  const d = new Date(texte)
  const z = (n: number) => String(n).padStart(2, '0')
  return `${z(d.getUTCDate())}/${z(d.getUTCMonth() + 1)}/${d.getUTCFullYear()} ${z(d.getUTCHours())}:${z(d.getUTCMinutes())}`
}

const JOURS = ['dim', 'lun', 'mar', 'mer', 'jeu', 'ven', 'sam']
export function jourCourt(texte: string): string {
  const [a, m, j] = texte.split('-').map(Number)
  return JOURS[new Date(a, m - 1, j).getDay()]
}

export const ROLES: Record<string, string> = {
  gerant: 'Gérant',
  caissier: 'Caissier',
  magasinier: 'Magasinier',
  comptable: 'Comptable',
}
