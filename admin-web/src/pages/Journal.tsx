import { useState } from 'react'
import { appel } from '../api'
import { Chargement, ChoixPeriode, MessageErreur, periodeParDefaut } from '../composants/communs'
import { useDonnees } from '../composants/donnees'
import { dateHeure, ROLES } from '../format'

interface Entree {
  id: string
  action: string
  libelle: string
  auteur: string | null
  role: string | null
  appareil_id: string | null
  objet_type: string
  objet_id: string
  avant: Record<string, unknown> | null
  apres: Record<string, unknown> | null
  occurred_at: string
}

interface Page {
  total: number
  suivant: string | null
  resultats: Entree[]
}

function valeurs(objet: Record<string, unknown> | null): string {
  if (!objet) return ''
  return Object.entries(objet)
    .map(([k, v]) => `${k} : ${typeof v === 'object' ? JSON.stringify(v) : String(v)}`)
    .join(' · ')
}

/** W05 — Journal d'audit, filtré par employé, type d'action et période (SP-81). */
export function Journal() {
  const [periode, setPeriode] = useState(periodeParDefaut(30))
  const [membre, setMembre] = useState('')
  const [action, setAction] = useState('')
  const [page, setPage] = useState(1)
  const membres = useDonnees(() => appel<{ id: string; nom: string; role: string }[]>('audit/membres'), 'membres')
  const actions = useDonnees(() => appel<{ action: string; libelle: string }[]>('audit/actions'), 'actions')
  const cle = `${periode.du}|${periode.au}|${membre}|${action}|${page}`
  const journal = useDonnees(
    () => appel<Page>('audit', { parametres: { ...periode, membre, action, page, taille: 50 } }),
    cle,
  )
  const j = journal.donnees

  function filtrer<T>(changer: (v: T) => void) {
    return (v: T) => {
      changer(v)
      setPage(1)
    }
  }

  return (
    <section aria-labelledby="titre-journal">
      <h1 id="titre-journal">Journal d'audit</h1>
      <div className="barre-filtres">
        <ChoixPeriode valeur={periode} changer={filtrer(setPeriode)} />
        <label>
          Employé
          <select value={membre} onChange={(e) => filtrer(setMembre)(e.target.value)}>
            <option value="">Tous</option>
            {membres.donnees?.map((m) => (
              <option key={m.id} value={m.id}>
                {m.nom} ({ROLES[m.role] ?? m.role})
              </option>
            ))}
          </select>
        </label>
        <label>
          Action
          <select value={action} onChange={(e) => filtrer(setAction)(e.target.value)}>
            <option value="">Toutes</option>
            {actions.donnees?.map((a) => (
              <option key={a.action} value={a.action}>
                {a.libelle}
              </option>
            ))}
          </select>
        </label>
      </div>
      <MessageErreur erreur={journal.erreur} reessayer={journal.recharger} />
      <Chargement actif={journal.chargement && !j}>
        {j && (
          <>
            <p className="discret">{j.total} entrée(s). Le journal ne se modifie pas et ne se supprime pas.</p>
            <table>
              <thead>
                <tr>
                  <th scope="col">Date</th>
                  <th scope="col">Action</th>
                  <th scope="col">Auteur</th>
                  <th scope="col">Avant</th>
                  <th scope="col">Après</th>
                </tr>
              </thead>
              <tbody>
                {j.resultats.map((e) => (
                  <tr key={e.id}>
                    <td>{dateHeure(e.occurred_at)}</td>
                    <td>{e.libelle}</td>
                    <td>
                      {e.auteur ?? 'Support plateforme'}
                      {e.appareil_id && <span className="discret"> · téléphone</span>}
                    </td>
                    <td className="details">{valeurs(e.avant)}</td>
                    <td className="details">{valeurs(e.apres)}</td>
                  </tr>
                ))}
                {j.resultats.length === 0 && (
                  <tr>
                    <td colSpan={5} className="discret">
                      Aucune entrée pour ces filtres.
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
            <div className="actions">
              <button type="button" className="secondaire" disabled={page === 1} onClick={() => setPage(page - 1)}>
                Précédent
              </button>
              <span className="discret">Page {page}</span>
              <button type="button" className="secondaire" disabled={!j.suivant} onClick={() => setPage(page + 1)}>
                Suivant
              </button>
            </div>
          </>
        )}
      </Chargement>
    </section>
  )
}
