import { useId, useState } from 'react'

export interface Point {
  cle: string
  etiquette: string
  valeur: number
  detail?: string
}

/**
 * Histogramme à une seule série (pas de légende) : colonnes de 24 px au plus, bout arrondi de
 * 4 px, ligne de base, valeur de la dernière colonne écrite, les autres au survol ou au clavier.
 * Une vue tableau donne les mêmes chiffres.
 */
export function Colonnes({
  points,
  formater,
  titre,
  hauteur = 180,
}: {
  points: Point[]
  formater: (v: number) => string
  titre: string
  hauteur?: number
}) {
  const [survol, setSurvol] = useState<number | null>(null)
  const [tableau, setTableau] = useState(false)
  const id = useId()
  const largeur = 640
  const marge = { haut: 22, bas: 24, gauche: 8, droite: 8 }
  const max = Math.max(0, ...points.map((p) => p.valeur))
  const pas = (largeur - marge.gauche - marge.droite) / Math.max(points.length, 1)
  const epaisseur = Math.min(24, Math.max(2, pas - 2))
  const utile = hauteur - marge.haut - marge.bas
  const y = (v: number) => marge.haut + utile - (max === 0 ? 0 : (v / max) * utile)
  const base = marge.haut + utile
  const etiquetteToutes = Math.ceil(points.length / 10)
  const actif = survol ?? points.length - 1

  return (
    <figure className="graphique" aria-labelledby={`${id}-titre`}>
      <figcaption id={`${id}-titre`}>
        {titre}
        <button type="button" className="lien" onClick={() => setTableau(!tableau)} aria-expanded={tableau}>
          {tableau ? 'Voir le graphique' : 'Voir le tableau'}
        </button>
      </figcaption>
      {tableau ? (
        <table>
          <thead>
            <tr>
              <th scope="col">Période</th>
              <th scope="col" className="nombre">
                Valeur
              </th>
            </tr>
          </thead>
          <tbody>
            {points.map((p) => (
              <tr key={p.cle}>
                <td>{p.etiquette}</td>
                <td className="nombre">{formater(p.valeur)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      ) : (
        <div className="zone-graphique">
          <svg viewBox={`0 0 ${largeur} ${hauteur}`} role="img" aria-label={`${titre} : ${points.length} périodes`}>
            <line x1={marge.gauche} x2={largeur - marge.droite} y1={base} y2={base} className="axe" />
            {points.map((p, i) => {
              const cx = marge.gauche + pas * i + pas / 2
              const h = Math.max(base - y(p.valeur), p.valeur > 0 ? 1 : 0)
              const r = Math.min(4, h, epaisseur / 2)
              const x = cx - epaisseur / 2
              const haut = base - h
              const chemin =
                h === 0
                  ? ''
                  : `M${x},${base} V${haut + r} Q${x},${haut} ${x + r},${haut} H${x + epaisseur - r} Q${x + epaisseur},${haut} ${x + epaisseur},${haut + r} V${base} Z`
              return (
                <g
                  key={p.cle}
                  tabIndex={0}
                  role="button"
                  aria-label={`${p.etiquette} : ${formater(p.valeur)}${p.detail ? `, ${p.detail}` : ''}`}
                  onMouseEnter={() => setSurvol(i)}
                  onMouseLeave={() => setSurvol(null)}
                  onFocus={() => setSurvol(i)}
                  onBlur={() => setSurvol(null)}
                >
                  {/* Cible de survol plus large que la colonne. */}
                  <rect x={cx - pas / 2} y={marge.haut} width={pas} height={utile} className="cible" />
                  {chemin && <path d={chemin} className={i === actif ? 'colonne active' : 'colonne'} />}
                  {i % etiquetteToutes === 0 && (
                    <text x={cx} y={hauteur - 6} textAnchor="middle" className="etiquette">
                      {p.etiquette}
                    </text>
                  )}
                </g>
              )
            })}
            {points.length > 0 && (
              <text
                x={Math.min(Math.max(marge.gauche + pas * actif + pas / 2, 60), largeur - 60)}
                y={Math.max(y(points[actif].valeur) - 6, 12)}
                textAnchor="middle"
                className="valeur"
              >
                {formater(points[actif].valeur)}
              </text>
            )}
          </svg>
          {survol !== null && points[survol] && (
            <div className="infobulle" role="status">
              <strong>{points[survol].etiquette}</strong>
              <span>{formater(points[survol].valeur)}</span>
              {points[survol].detail && <span className="discret">{points[survol].detail}</span>}
            </div>
          )}
        </div>
      )}
    </figure>
  )
}
