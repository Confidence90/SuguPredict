import { useState, type FormEvent } from 'react'
import { appel, ErreurApi } from '../api'
import { Chargement, MessageErreur } from '../composants/communs'
import { useDonnees } from '../composants/donnees'
import { ROLES } from '../format'

interface Membre {
  id: string
  telephone: string
  nom_complet: string
  role: string
  actif: boolean
  prefixe_recu: string
}

/** W06 — Employés (SP-12, SP-15) : ajout, rôle, désactivation. Gérant seulement. */
export function Employes() {
  const liste = useDonnees(async () => {
    const r = await appel<{ resultats: Membre[] } | Membre[]>('membres', { parametres: { taille: 200 } })
    return Array.isArray(r) ? r : r.resultats
  }, 'membres')
  const [erreur, setErreur] = useState('')
  const [form, setForm] = useState({ telephone: '', nom_complet: '', role: 'caissier', mot_de_passe_provisoire: '' })

  async function modifier(m: Membre, changement: Partial<Pick<Membre, 'role' | 'actif'>>) {
    setErreur('')
    try {
      await appel(`membres/${m.id}`, { methode: 'PATCH', corps: changement })
      liste.recharger()
    } catch (e) {
      setErreur(e instanceof ErreurApi ? e.message : 'Modification impossible.')
    }
  }

  async function ajouter(e: FormEvent) {
    e.preventDefault()
    setErreur('')
    try {
      await appel('membres', {
        methode: 'POST',
        corps: { ...form, mot_de_passe_provisoire: form.mot_de_passe_provisoire || undefined },
      })
      setForm({ telephone: '', nom_complet: '', role: 'caissier', mot_de_passe_provisoire: '' })
      liste.recharger()
    } catch (err) {
      setErreur(err instanceof ErreurApi ? err.message : 'Ajout impossible.')
    }
  }

  return (
    <section aria-labelledby="titre-employes">
      <h1 id="titre-employes">Employés</h1>
      <MessageErreur erreur={liste.erreur} reessayer={liste.recharger} />
      {erreur && (
        <p role="alert" className="alerte">
          {erreur}
        </p>
      )}
      <Chargement actif={liste.chargement && !liste.donnees}>
        <table>
          <thead>
            <tr>
              <th scope="col">Nom</th>
              <th scope="col">Téléphone</th>
              <th scope="col">Rôle</th>
              <th scope="col">Reçus</th>
              <th scope="col">Accès</th>
            </tr>
          </thead>
          <tbody>
            {liste.donnees?.map((m) => (
              <tr key={m.id} className={m.actif ? undefined : 'inactif'}>
                <td>{m.nom_complet}</td>
                <td>{m.telephone}</td>
                <td>
                  <select aria-label={`Rôle de ${m.nom_complet}`} value={m.role} onChange={(e) => modifier(m, { role: e.target.value })}>
                    {Object.entries(ROLES).map(([code, nom]) => (
                      <option key={code} value={code}>
                        {nom}
                      </option>
                    ))}
                  </select>
                </td>
                <td>{m.prefixe_recu}</td>
                <td>
                  <button type="button" className="secondaire" onClick={() => modifier(m, { actif: !m.actif })}>
                    {m.actif ? 'Désactiver' : 'Réactiver'}
                  </button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </Chargement>
      <form onSubmit={ajouter} className="carte formulaire">
        <h2>Ajouter un employé</h2>
        <label>
          Téléphone
          <input required type="tel" value={form.telephone} onChange={(e) => setForm({ ...form, telephone: e.target.value })} />
        </label>
        <label>
          Nom complet
          <input required value={form.nom_complet} onChange={(e) => setForm({ ...form, nom_complet: e.target.value })} />
        </label>
        <label>
          Rôle
          <select value={form.role} onChange={(e) => setForm({ ...form, role: e.target.value })}>
            {Object.entries(ROLES).map(([code, nom]) => (
              <option key={code} value={code}>
                {nom}
              </option>
            ))}
          </select>
        </label>
        <label>
          Mot de passe provisoire <span className="discret">(si la personne n'a pas encore de compte)</span>
          <input
            type="text"
            autoComplete="new-password"
            value={form.mot_de_passe_provisoire}
            onChange={(e) => setForm({ ...form, mot_de_passe_provisoire: e.target.value })}
          />
        </label>
        <button type="submit">Ajouter</button>
      </form>
    </section>
  )
}
