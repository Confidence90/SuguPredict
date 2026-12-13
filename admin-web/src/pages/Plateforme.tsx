import { useState, type FormEvent } from 'react'
import { appel, ErreurApi, telecharger } from '../api'
import { Colonnes } from '../composants/Colonnes'
import { Chargement, Chiffre, MessageErreur } from '../composants/communs'
import { useDonnees } from '../composants/donnees'
import { date, dateHeure, fcfa, ROLES } from '../format'

interface EtatBoutique {
  id: string
  nom: string
  telephone: string
  statut: 'essai' | 'active' | 'suspendue'
  cree_le: string
  fin_essai: string | null
  jours_restants_essai: number | null
  abonnement: { statut: string; formule: string; fin: string | null; note: string }
  gerant: { nom: string; telephone: string } | null
  membres_actifs: number
  derniere_synchro: string | null
  ventes_7j: { nombre: number; total: number }
  derniere_vente: string | null
  jours_sans_vente: number
}

interface Detail extends EtatBoutique {
  membres: { id: string; nom: string; telephone: string; role: string; actif: boolean }[]
  appareils: { id: string; modele: string; derniere_synchro: string | null; revoque: boolean }[]
}

const STATUTS: Record<string, string> = { essai: 'Essai', active: 'Active', suspendue: 'Suspendue' }

/** A01, A02 — État des boutiques, assistance au gérant, essais et abonnements (SP-90 à SP-92). */
export function Boutiques() {
  const [recherche, setRecherche] = useState('')
  const [statut, setStatut] = useState('')
  const [choisie, setChoisie] = useState<string | null>(null)
  const liste = useDonnees(
    () =>
      appel<{
        resultats: EtatBoutique[]
        essais_bientot_finis: { id: string; nom: string; fin_essai: string }[]
        a_relancer: { id: string; nom: string; gerant: { nom: string; telephone: string } | null; jours_sans_vente: number }[]
      }>(
        'plateforme/boutiques',
        { parametres: { q: recherche, statut } },
      ),
    `${recherche}|${statut}`,
  )
  const l = liste.donnees

  return (
    <section aria-labelledby="titre-boutiques">
      <h1 id="titre-boutiques">Boutiques</h1>
      {l && l.essais_bientot_finis.length > 0 && (
        <div className="encadre" role="status">
          <strong>Essais qui se terminent dans 7 jours ou moins :</strong>{' '}
          {l.essais_bientot_finis.map((b) => `${b.nom} (${date(b.fin_essai)})`).join(', ')}
        </div>
      )}
      {l && l.a_relancer.length > 0 && (
        <div className="encadre" role="status">
          <strong>À appeler : aucune vente depuis 3 jours ou plus.</strong>
          <ul>
            {l.a_relancer.map((b) => (
              <li key={b.id}>
                <button type="button" className="lien" onClick={() => setChoisie(b.id)}>
                  {b.nom}
                </button>{' '}
                · {b.jours_sans_vente} jour(s) sans vente
                {b.gerant && ` · ${b.gerant.nom}, ${b.gerant.telephone}`}
              </li>
            ))}
          </ul>
        </div>
      )}
      <div className="barre-filtres">
        <label>
          Recherche
          <input type="search" placeholder="Nom ou téléphone" value={recherche} onChange={(e) => setRecherche(e.target.value)} />
        </label>
        <label>
          Statut
          <select value={statut} onChange={(e) => setStatut(e.target.value)}>
            <option value="">Tous</option>
            {Object.entries(STATUTS).map(([k, v]) => (
              <option key={k} value={k}>
                {v}
              </option>
            ))}
          </select>
        </label>
      </div>
      <MessageErreur erreur={liste.erreur} reessayer={liste.recharger} />
      <Chargement actif={liste.chargement && !l}>
        <table>
          <thead>
            <tr>
              <th scope="col">Boutique</th>
              <th scope="col">Statut</th>
              <th scope="col">Gérant</th>
              <th scope="col" className="nombre">Utilisateurs</th>
              <th scope="col">Dernière synchro</th>
              <th scope="col" className="nombre">Ventes 7 j</th>
              <th scope="col"><span className="visuellement-cache">Actions</span></th>
            </tr>
          </thead>
          <tbody>
            {l?.resultats.map((b) => (
              <tr key={b.id}>
                <td>
                  {b.nom}
                  <div className="discret">créée le {date(b.cree_le)}</div>
                </td>
                <td>
                  <span className={`pastille ${b.statut}`}>{STATUTS[b.statut]}</span>
                  {b.jours_restants_essai !== null && (
                    <div className="discret">
                      {b.jours_restants_essai >= 0 ? `fin dans ${b.jours_restants_essai} j` : 'essai terminé'}
                    </div>
                  )}
                </td>
                <td>
                  {b.gerant?.nom ?? '—'}
                  <div className="discret">{b.gerant?.telephone}</div>
                </td>
                <td className="nombre">{b.membres_actifs}</td>
                <td>
                  {b.derniere_synchro ? dateHeure(b.derniere_synchro) : 'jamais'}
                  <div className="discret">
                    {b.derniere_vente ? `${b.jours_sans_vente} j sans vente` : 'aucune vente'}
                  </div>
                </td>
                <td className="nombre">
                  {b.ventes_7j.nombre}
                  <div className="discret">{fcfa(b.ventes_7j.total)}</div>
                </td>
                <td>
                  <button type="button" className="secondaire" onClick={() => setChoisie(b.id)}>
                    Gérer
                  </button>
                </td>
              </tr>
            ))}
            {l?.resultats.length === 0 && (
              <tr>
                <td colSpan={7} className="discret">
                  Aucune boutique.
                </td>
              </tr>
            )}
          </tbody>
        </table>
      </Chargement>
      {choisie && (
        <FicheBoutique
          id={choisie}
          fermer={() => setChoisie(null)}
          apresChangement={liste.recharger}
        />
      )}
    </section>
  )
}

function FicheBoutique({ id, fermer, apresChangement }: { id: string; fermer: () => void; apresChangement: () => void }) {
  const fiche = useDonnees(() => appel<Detail>(`plateforme/boutiques/${id}`), id)
  const [motif, setMotif] = useState('')
  const [erreur, setErreur] = useState('')
  const [acces, setAcces] = useState<{ gerant: string; telephone: string; mot_de_passe_provisoire: string } | null>(null)
  const [abonnement, setAbonnement] = useState<Record<string, string>>({})
  const b = fiche.donnees

  async function agir(action: () => Promise<unknown>) {
    setErreur('')
    try {
      await action()
      fiche.recharger()
      apresChangement()
    } catch (e) {
      setErreur(e instanceof ErreurApi ? e.message : 'Action impossible.')
    }
  }

  function enregistrerAbonnement(e: FormEvent) {
    e.preventDefault()
    const corps = Object.fromEntries(Object.entries(abonnement).map(([k, v]) => [k, v === '' && (k === 'fin' || k === 'fin_essai') ? null : v]))
    void agir(() => appel(`plateforme/boutiques/${id}/abonnement`, { methode: 'PATCH', corps })).then(() => setAbonnement({}))
  }

  return (
    <div className="panneau" role="dialog" aria-modal="false" aria-labelledby="titre-fiche">
      <div className="entete">
        <h2 id="titre-fiche">{b?.nom ?? 'Boutique'}</h2>
        <button type="button" className="lien" onClick={fermer}>
          Fermer
        </button>
      </div>
      <MessageErreur erreur={fiche.erreur} />
      {erreur && (
        <p role="alert" className="alerte">
          {erreur}
        </p>
      )}
      {b && (
        <>
          <p>
            Statut : <span className={`pastille ${b.statut}`}>{STATUTS[b.statut]}</span> · identifiant <code>{b.id}</code>
          </p>
          <h3>Assistance</h3>
          {b.statut === 'suspendue' ? (
            <button type="button" onClick={() => agir(() => appel(`plateforme/boutiques/${id}/reactivation`, { methode: 'POST' }))}>
              Réactiver la boutique
            </button>
          ) : (
            <div className="actions">
              <label>
                Motif de suspension
                <input value={motif} onChange={(e) => setMotif(e.target.value)} />
              </label>
              <button
                type="button"
                className="danger"
                disabled={motif.trim().length < 3}
                onClick={() =>
                  agir(() => appel(`plateforme/boutiques/${id}/suspension`, { methode: 'POST', corps: { motif } })).then(() =>
                    setMotif(''),
                  )
                }
              >
                Suspendre
              </button>
            </div>
          )}
          <div className="actions">
            <button
              type="button"
              className="secondaire"
              onClick={() =>
                agir(async () =>
                  setAcces(
                    await appel(`plateforme/boutiques/${id}/reinitialisation-gerant`, { methode: 'POST', corps: {} }),
                  ),
                )
              }
            >
              Réinitialiser l'accès du gérant
            </button>
          </div>
          {acces && (
            <div className="encadre" role="status">
              Mot de passe provisoire de {acces.gerant} ({acces.telephone}) :{' '}
              <code data-testid="mot-de-passe-provisoire">{acces.mot_de_passe_provisoire}</code>
              <p className="discret">À dicter au gérant : il le changera à sa prochaine connexion. Il ne sera plus affiché.</p>
            </div>
          )}
          <h3>Essai et abonnement</h3>
          <form onSubmit={enregistrerAbonnement} className="formulaire-ligne">
            <label>
              Fin d'essai
              <input type="date" defaultValue={b.fin_essai ?? ''} onChange={(e) => setAbonnement({ ...abonnement, fin_essai: e.target.value })} />
            </label>
            <label>
              Statut
              <select defaultValue={b.abonnement.statut} onChange={(e) => setAbonnement({ ...abonnement, statut: e.target.value })}>
                <option value="essai">Essai</option>
                <option value="payant">Payant</option>
                <option value="expire">Expiré</option>
              </select>
            </label>
            <label>
              Formule
              <input defaultValue={b.abonnement.formule} onChange={(e) => setAbonnement({ ...abonnement, formule: e.target.value })} />
            </label>
            <label>
              Échéance
              <input type="date" defaultValue={b.abonnement.fin ?? ''} onChange={(e) => setAbonnement({ ...abonnement, fin: e.target.value })} />
            </label>
            <label>
              Note
              <input defaultValue={b.abonnement.note} onChange={(e) => setAbonnement({ ...abonnement, note: e.target.value })} />
            </label>
            <button type="submit" disabled={Object.keys(abonnement).length === 0}>
              Enregistrer
            </button>
          </form>
          <h3>Membres</h3>
          <ul>
            {b.membres.map((m) => (
              <li key={m.id} className={m.actif ? undefined : 'inactif'}>
                {m.nom} · {ROLES[m.role]} · {m.telephone}
                {!m.actif && ' (désactivé)'}
              </li>
            ))}
          </ul>
          <h3>Téléphones</h3>
          <ul>
            {b.appareils.map((a) => (
              <li key={a.id}>
                {a.modele || 'Android'} · {a.derniere_synchro ? `synchro ${dateHeure(a.derniere_synchro)}` : 'jamais synchronisé'}
                {a.revoque && ' (révoqué)'}
              </li>
            ))}
            {b.appareils.length === 0 && <li className="discret">Aucun téléphone enregistré.</li>}
          </ul>
        </>
      )}
    </div>
  )
}

/** Activation manuelle des comptes pendant le pilote. */
export function ComptesEnAttente() {
  const liste = useDonnees(
    () => appel<{ id: string; nom_complet: string; telephone: string; cree_le: string }[]>('plateforme/comptes-en-attente'),
    'attente',
  )
  const [erreur, setErreur] = useState('')
  return (
    <section aria-labelledby="titre-attente">
      <h1 id="titre-attente">Comptes à activer</h1>
      <p className="discret">Pendant le pilote, aucun SMS n'est envoyé : vérifiez la personne par téléphone avant d'activer.</p>
      <MessageErreur erreur={liste.erreur} reessayer={liste.recharger} />
      {erreur && (
        <p role="alert" className="alerte">
          {erreur}
        </p>
      )}
      <Chargement actif={liste.chargement && !liste.donnees}>
        <table>
          <tbody>
            {liste.donnees?.map((u) => (
              <tr key={u.id}>
                <td>{u.nom_complet}</td>
                <td>{u.telephone}</td>
                <td>{dateHeure(u.cree_le)}</td>
                <td>
                  <button
                    type="button"
                    onClick={async () => {
                      setErreur('')
                      try {
                        await appel(`plateforme/comptes/${u.id}/activation`, { methode: 'POST' })
                        liste.recharger()
                      } catch (e) {
                        setErreur(e instanceof ErreurApi ? e.message : 'Activation impossible.')
                      }
                    }}
                  >
                    Activer
                  </button>
                </td>
              </tr>
            ))}
            {liste.donnees?.length === 0 && (
              <tr>
                <td className="discret">Aucun compte en attente.</td>
              </tr>
            )}
          </tbody>
        </table>
      </Chargement>
    </section>
  )
}

interface Indicateurs {
  boutiques: Record<string, number>
  activation: { activees: number; taux: number | null }
  jours_actifs_30j: { moyenne: number | null; par_boutique: { boutique: string; jours: number }[] }
  retention_30j: { eligibles: number; retenues: number; taux: number | null }
  actives_7j: number
  par_jour: { jour: string; ventes: number; rejets: number; boutiques_actives: number }[]
  erreurs_synchro_30j: number
}

const pct = (v: number | null) => (v === null ? '—' : `${String(v).replace('.', ',')} %`)

/** A03 — Indicateurs du pilote (SP-100), calculés sur des compteurs anonymes. */
export function IndicateursPilote() {
  const { donnees: i, erreur, chargement, recharger } = useDonnees(() => appel<Indicateurs>('plateforme/indicateurs'), 'ind')
  return (
    <section aria-labelledby="titre-indicateurs">
      <div className="entete">
        <h1 id="titre-indicateurs">Indicateurs du pilote</h1>
        <button type="button" className="secondaire" onClick={() => void telecharger('plateforme/evenements.csv')}>
          Événements anonymisés (CSV)
        </button>
      </div>
      <MessageErreur erreur={erreur} reessayer={recharger} />
      <Chargement actif={chargement && !i}>
        {i && (
          <>
            <div className="grille-chiffres">
              <Chiffre titre="Boutiques" valeur={String(i.boutiques.total)} detail={`${i.actives_7j} active(s) sur 7 jours`} />
              <Chiffre titre="Activation" valeur={pct(i.activation.taux)} detail={`${i.activation.activees} ont vendu au moins une fois`} />
              <Chiffre titre="Jours actifs / 30" valeur={i.jours_actifs_30j.moyenne === null ? '—' : String(i.jours_actifs_30j.moyenne).replace('.', ',')} detail="moyenne par boutique" />
              <Chiffre
                titre="Rétention à 30 jours"
                valeur={pct(i.retention_30j.taux)}
                detail={`${i.retention_30j.retenues} / ${i.retention_30j.eligibles} boutiques de plus de 30 jours`}
              />
            </div>
            <Colonnes
              titre="Ventes enregistrées par jour (toutes boutiques)"
              formater={(v) => `${v} vente(s)`}
              points={i.par_jour.map((p) => ({
                cle: p.jour,
                etiquette: date(p.jour).slice(0, 5),
                valeur: p.ventes,
                detail: `${p.boutiques_actives} boutique(s) active(s)`,
              }))}
            />
            <Colonnes
              titre={`Opérations refusées par jour (${i.erreurs_synchro_30j} sur 30 jours)`}
              formater={(v) => `${v} refus`}
              hauteur={120}
              points={i.par_jour.map((p) => ({ cle: p.jour, etiquette: date(p.jour).slice(0, 5), valeur: p.rejets }))}
            />
            <p className="discret">
              Boutique active : au moins une opération envoyée ce jour-là. Retenue à 30 jours : créée il y a 30 jours ou
              plus et active dans les 7 derniers jours. Aucun contenu de vente ni nom de client n'est compté.
            </p>
          </>
        )}
      </Chargement>
    </section>
  )
}
