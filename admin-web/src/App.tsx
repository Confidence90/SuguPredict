import { useEffect, useState, type ReactNode } from 'react'
import { Connexion } from './pages/Connexion'
import { ChoixEspace } from './pages/ChoixEspace'
import { Employes } from './pages/Employes'
import { Exports } from './pages/Exports'
import { Journal } from './pages/Journal'
import { Marges } from './pages/Marges'
import { MotDePasse } from './pages/MotDePasse'
import { Boutiques, ComptesEnAttente, IndicateursPilote } from './pages/Plateforme'
import { Commandes } from './pages/Commandes'
import { ImportCatalogue } from './pages/ImportCatalogue'
import { TableauDeBord } from './pages/TableauDeBord'
import { Ventes } from './pages/Ventes'
import { ROLES } from './format'
import { useSession } from './session'

interface Rubrique {
  chemin: string
  titre: string
  permission?: string
  page: () => ReactNode
}

/** Écrans W02 à W06 : chaque rubrique n'apparaît qu'avec la permission correspondante. */
const RUBRIQUES_BOUTIQUE: Rubrique[] = [
  { chemin: 'tableau-de-bord', titre: 'Tableau de bord', permission: 'rapports.consulter', page: () => <TableauDeBord /> },
  { chemin: 'ventes', titre: 'Ventes', permission: 'rapports.consulter', page: () => <Ventes /> },
  { chemin: 'marges', titre: 'Marges', permission: 'rapports.consulter', page: () => <Marges /> },
  { chemin: 'commandes', titre: 'À commander', permission: 'rapports.consulter', page: () => <Commandes /> },
  { chemin: 'import', titre: 'Importer le catalogue', permission: 'catalogue.modifier', page: () => <ImportCatalogue /> },
  { chemin: 'exports', titre: 'Exports', permission: 'exports.generer', page: () => <Exports /> },
  { chemin: 'journal', titre: 'Journal', permission: 'audit.consulter', page: () => <Journal /> },
  { chemin: 'employes', titre: 'Employés', permission: 'membres.gerer', page: () => <Employes /> },
]

/** Écrans A01 à A03, réservés aux administrateurs de la plateforme. */
const RUBRIQUES_PLATEFORME: Rubrique[] = [
  { chemin: 'plateforme/boutiques', titre: 'Boutiques', page: () => <Boutiques /> },
  { chemin: 'plateforme/comptes', titre: 'Comptes à activer', page: () => <ComptesEnAttente /> },
  { chemin: 'plateforme/indicateurs', titre: 'Indicateurs', page: () => <IndicateursPilote /> },
]

function lireChemin() {
  return window.location.hash.replace(/^#\/?/, '')
}

function aller(chemin: string) {
  window.location.hash = `/${chemin}`
}

function useChemin() {
  const [chemin, setChemin] = useState(lireChemin)
  useEffect(() => {
    const suivre = () => setChemin(lireChemin())
    window.addEventListener('hashchange', suivre)
    return () => window.removeEventListener('hashchange', suivre)
  }, [])
  return chemin
}

function Cadre({
  titre,
  sousTitre,
  rubriques,
  active,
  changerEspace,
  children,
}: {
  titre: string
  sousTitre: string
  rubriques: Rubrique[]
  active: string
  changerEspace?: () => void
  children: ReactNode
}) {
  const session = useSession()
  return (
    <div className="cadre">
      <header className="bandeau">
        <div>
          <strong>{titre}</strong>
          <span className="discret"> · {sousTitre}</span>
        </div>
        <div className="actions">
          {changerEspace && (
            <button type="button" className="lien" onClick={changerEspace}>
              Changer d'espace
            </button>
          )}
          <button type="button" className="lien" onClick={() => void session.deconnecter()}>
            Se déconnecter
          </button>
        </div>
      </header>
      <nav aria-label="Rubriques" className="navigation">
        <ul>
          {rubriques.map((r) => (
            <li key={r.chemin}>
              <a href={`#/${r.chemin}`} aria-current={r.chemin === active ? 'page' : undefined}>
                {r.titre}
              </a>
            </li>
          ))}
        </ul>
      </nav>
      <main className="contenu">{children}</main>
    </div>
  )
}

export default function App() {
  const session = useSession()
  const chemin = useChemin()

  if (!session.utilisateur) return <Connexion />
  if (session.utilisateur.doit_changer_mot_de_passe) {
    return <MotDePasse apresChangement={session.motDePasseChange} />
  }

  const admin = session.utilisateur.est_admin_plateforme === true
  if (admin && chemin.startsWith('plateforme')) {
    const r = RUBRIQUES_PLATEFORME.find((x) => x.chemin === chemin) ?? RUBRIQUES_PLATEFORME[0]
    return (
      <Cadre
        titre="SuguPredict"
        sousTitre="Plateforme"
        rubriques={RUBRIQUES_PLATEFORME}
        active={r.chemin}
        changerEspace={() => {
          session.quitterBoutique()
          aller('')
        }}
      >
        {r.page()}
      </Cadre>
    )
  }

  if (!session.espace) return <ChoixEspace ouvrirPlateforme={() => aller('plateforme/boutiques')} />

  const permises = RUBRIQUES_BOUTIQUE.filter((r) => !r.permission || session.peut(r.permission))
  const espace = session.espace
  const changerEspace = () => {
    session.quitterBoutique()
    aller('')
  }
  if (permises.length === 0) {
    return (
      <Cadre titre={espace.boutique.nom} sousTitre={ROLES[espace.membre.role]} rubriques={[]} active="" changerEspace={changerEspace}>
        <p className="encadre">
          Votre rôle ne donne accès à aucune rubrique de la console. Utilisez l'application sur le téléphone.
        </p>
      </Cadre>
    )
  }
  const r = permises.find((x) => x.chemin === chemin) ?? permises[0]
  return (
    <Cadre
      titre={espace.boutique.nom}
      sousTitre={ROLES[espace.membre.role] ?? espace.membre.role}
      rubriques={permises}
      active={r.chemin}
      changerEspace={changerEspace}
    >
      {espace.boutique.statut === 'suspendue' && (
        <p className="alerte" role="alert">
          Cette boutique est suspendue : contactez le support SuguPredict.
        </p>
      )}
      {r.page()}
    </Cadre>
  )
}
