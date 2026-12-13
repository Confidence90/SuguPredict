import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import App from '../App'
import { Colonnes } from '../composants/Colonnes'
import { FournisseurSession } from '../session'
import { erreur, fauxServeur, type Requete, GERANT, JETONS, TABLEAU } from './serveur'

function demarrer() {
  return render(
    <FournisseurSession>
      <App />
    </FournisseurSession>,
  )
}

function dejaConnecte(utilisateur = GERANT, espace?: object) {
  sessionStorage.setItem('sugupredict.jetons', JSON.stringify(JETONS))
  sessionStorage.setItem('sugupredict.session', JSON.stringify({ utilisateur, adhesions: [], espace: espace ?? null }))
}

const ESPACE_COMPTABLE = {
  boutique: { id: 'b1', nom: 'Boutique Awa', statut: 'active', fin_essai: null },
  membre: { id: 'm2', role: 'comptable' },
  permissions: ['rapports.consulter', 'exports.generer', 'audit.consulter'],
}

beforeEach(() => {
  window.location.hash = ''
})
afterEach(() => {
  vi.unstubAllGlobals()
})

describe('connexion et espaces', () => {
  it('connecte le gérant, ouvre sa boutique et affiche le tableau de bord avec la mention estimation', async () => {
    const { requetes } = fauxServeur({
      'POST auth/connexion': {
        jetons: JETONS,
        utilisateur: GERANT,
        boutiques: [
          { boutique_id: 'b1', boutique_nom: 'Boutique Awa', membre_id: 'm1', role: 'gerant' },
          { boutique_id: 'b2', boutique_nom: 'Dépôt Sikasso', membre_id: 'm9', role: 'vendeur' },
        ],
      },
      'POST auth/boutique': {
        jetons: { acces: 'acces-boutique', rafraichissement: 'r2' },
        boutique: { id: 'b1', nom: 'Boutique Awa', statut: 'active', fin_essai: null },
        membre: { id: 'm1', role: 'gerant' },
      },
      'GET moi': { permissions: ['rapports.consulter', 'exports.generer', 'audit.consulter', 'membres.gerer'] },
      'GET rapports/tableau-de-bord': TABLEAU,
    })
    const u = userEvent.setup()
    demarrer()
    await u.type(screen.getByLabelText('Téléphone'), '70000001')
    await u.type(screen.getByLabelText('Mot de passe'), 'secret123')
    await u.click(screen.getByRole('button', { name: 'Se connecter' }))

    expect(await screen.findByText(/réservée aux gérants et aux comptables.*Dépôt Sikasso/)).toBeInTheDocument()
    await u.click(screen.getByRole('button', { name: /Boutique Awa/ }))

    expect(await screen.findByRole('heading', { name: /Tableau de bord du 13\/12\/2026/ })).toBeInTheDocument()
    expect(screen.getByText(/\+50 % par rapport à hier/)).toBeInTheDocument()
    expect(screen.getByText(/Estimation de gestion/)).toBeInTheDocument()
    const nav = screen.getByRole('navigation', { name: 'Rubriques' })
    expect(within(nav).getAllByRole('link').map((l) => l.textContent)).toEqual([
      'Tableau de bord',
      'Ventes',
      'Marges',
      'À commander',
      'Exports',
      'Journal',
      'Employés',
    ])
    const tdb = requetes.find((r) => r.chemin === 'rapports/tableau-de-bord')
    expect(tdb?.autorisation).toBe('Bearer acces-boutique')
  })

  it('demande le code de double authentification quand le serveur l’exige', async () => {
    fauxServeur({
      'POST auth/connexion': (r: Requete) =>
        (r.corps as { code_mfa?: string }).code_mfa
          ? { jetons: JETONS, utilisateur: { ...GERANT, est_admin_plateforme: true }, boutiques: [] }
          : erreur(401, 'mfa_requis'),
    })
    const u = userEvent.setup()
    demarrer()
    await u.type(screen.getByLabelText('Téléphone'), '70000001')
    await u.type(screen.getByLabelText('Mot de passe'), 'secret123')
    await u.click(screen.getByRole('button', { name: 'Se connecter' }))
    await u.type(await screen.findByLabelText('Code de double authentification'), '123456')
    await u.click(screen.getByRole('button', { name: 'Se connecter' }))
    expect(await screen.findByRole('button', { name: 'Espace plateforme' })).toBeInTheDocument()
  })

  it('impose le changement d’un mot de passe provisoire', async () => {
    dejaConnecte({ ...GERANT, doit_changer_mot_de_passe: true })
    const { requetes } = fauxServeur({ 'POST auth/mot-de-passe': JETONS })
    const u = userEvent.setup()
    demarrer()
    await u.type(screen.getByLabelText('Mot de passe provisoire'), 'Prov1soire')
    await u.type(screen.getByLabelText('Nouveau mot de passe'), 'nouveau-secret')
    await u.type(screen.getByLabelText('Confirmer'), 'nouveau-secret')
    await u.click(screen.getByRole('button', { name: 'Enregistrer' }))
    expect(await screen.findByText(/Bonjour Awa Traoré/)).toBeInTheDocument()
    expect(requetes[0].corps).toEqual({ ancien_mot_de_passe: 'Prov1soire', nouveau_mot_de_passe: 'nouveau-secret' })
  })

  it('renouvelle le jeton expiré puis rejoue la requête', async () => {
    dejaConnecte(GERANT, { ...ESPACE_COMPTABLE, membre: { id: 'm1', role: 'gerant' } })
    let appels = 0
    const { requetes } = fauxServeur({
      'GET rapports/tableau-de-bord': () =>
        ++appels === 1 ? erreur(401, 'token_not_valid') : TABLEAU,
      'POST auth/rafraichir': { acces: 'acces-2' },
    })
    demarrer()
    expect(await screen.findByRole('heading', { name: /Tableau de bord du/ })).toBeInTheDocument()
    expect(requetes.at(-1)?.autorisation).toBe('Bearer acces-2')
  })

  it('renvoie à la connexion quand la boutique est suspendue', async () => {
    dejaConnecte(GERANT, ESPACE_COMPTABLE)
    fauxServeur({
      'GET rapports/tableau-de-bord': erreur(401, 'boutique_suspendue'),
    })
    demarrer()
    expect(await screen.findByRole('button', { name: 'Se connecter' })).toBeInTheDocument()
  })
})

describe('rubriques de la boutique', () => {
  it('le comptable ne voit pas la gestion des employés, même par l’adresse', async () => {
    dejaConnecte(GERANT, ESPACE_COMPTABLE)
    window.location.hash = '/employes'
    fauxServeur({ 'GET rapports/tableau-de-bord': TABLEAU })
    demarrer()
    expect(await screen.findByRole('heading', { name: /Tableau de bord/ })).toBeInTheDocument()
    expect(screen.queryByRole('link', { name: 'Employés' })).not.toBeInTheDocument()
  })

  it('filtre le journal d’audit par employé et par type d’action', async () => {
    dejaConnecte(GERANT, ESPACE_COMPTABLE)
    window.location.hash = '/journal'
    const { requetes } = fauxServeur({
      'GET audit/membres': [{ id: 'm3', nom: 'Moussa', role: 'vendeur' }],
      'GET audit/actions': [
        { action: 'vente.', libelle: 'Ventes (toutes)' },
        { action: 'vente.annulee', libelle: 'Vente annulée' },
      ],
      'GET audit': {
        total: 1,
        suivant: null,
        resultats: [
          {
            id: 1,
            action: 'vente.annulee',
            libelle: 'Vente annulée',
            membre_nom: 'Moussa',
            role: 'vendeur',
            appareil_id: null,
            objet_type: 'vente',
            objet_id: 'v1',
            avant: { statut: 'validee' },
            apres: { statut: 'annulee', motif: 'erreur' },
            occurred_at: '2026-12-12T10:00:00Z',
            received_at: '2026-12-12T10:05:00Z',
          },
        ],
      },
    })
    const u = userEvent.setup()
    demarrer()
    expect(await screen.findByText(/motif : erreur/)).toBeInTheDocument()
    await u.selectOptions(await screen.findByLabelText('Employé'), 'm3')
    await u.selectOptions(screen.getByLabelText('Action'), 'vente.annulee')
    await waitFor(() => {
      const p = requetes.filter((r) => r.chemin === 'audit').at(-1)!.parametres
      expect(p.get('membre')).toBe('m3')
      expect(p.get('action')).toBe('vente.annulee')
      expect(p.get('du')).toMatch(/^\d{4}-\d{2}-\d{2}$/)
    })
  })
})

describe('espace plateforme', () => {
  const ADMIN = { ...GERANT, est_admin_plateforme: true }
  const BOUTIQUE = {
    id: 'b1',
    nom: 'Boutique Awa',
    telephone: '+22370000001',
    statut: 'essai',
    cree_le: '2026-11-20T08:00:00Z',
    fin_essai: '2026-12-18',
    jours_restants_essai: 5,
    abonnement: { statut: 'essai', formule: '', fin: null, note: '' },
    gerant: { nom: 'Awa Traoré', telephone: '+22370000001' },
    membres_actifs: 3,
    derniere_synchro: '2026-12-13T09:00:00Z',
    ventes_7j: { nombre: 42, total: 380000 },
    derniere_vente: '2026-12-09T09:00:00Z',
    jours_sans_vente: 4,
  }

  it('liste les boutiques, signale les essais finissants et réinitialise l’accès du gérant', async () => {
    dejaConnecte(ADMIN)
    window.location.hash = '/plateforme/boutiques'
    const { requetes } = fauxServeur({
      'GET plateforme/boutiques': {
        resultats: [BOUTIQUE],
        essais_bientot_finis: [{ id: 'b1', nom: 'Boutique Awa', fin_essai: '2026-12-18' }],
        a_relancer: [
          { id: 'b1', nom: 'Boutique Awa', gerant: { nom: 'Awa Traoré', telephone: '+22370000001' }, jours_sans_vente: 4 },
        ],
      },
      'GET plateforme/boutiques/b1': {
        ...BOUTIQUE,
        membres: [{ id: 'm1', nom: 'Awa Traoré', telephone: '+22370000001', role: 'gerant', actif: true }],
        appareils: [],
      },
      'POST plateforme/boutiques/b1/reinitialisation-gerant': {
        gerant: 'Awa Traoré',
        telephone: '+22370000001',
        mot_de_passe_provisoire: 'K7m2Qp9xZa',
      },
      'POST plateforme/boutiques/b1/suspension': { id: 'b1', statut: 'suspendue' },
    })
    const u = userEvent.setup()
    demarrer()
    expect(await screen.findByText(/Essais qui se terminent/)).toBeInTheDocument()
    expect(screen.getByText('fin dans 5 j')).toBeInTheDocument()
    expect(screen.getByText(/À appeler/)).toBeInTheDocument()
    expect(screen.getByText(/4 jour\(s\) sans vente · Awa Traoré, \+22370000001/)).toBeInTheDocument()

    await u.click(screen.getByRole('button', { name: 'Gérer' }))
    const fiche = await screen.findByRole('dialog')
    const suspendre = within(fiche).getByRole('button', { name: 'Suspendre' })
    expect(suspendre).toBeDisabled()

    await u.click(within(fiche).getByRole('button', { name: /Réinitialiser l'accès/ }))
    expect(await screen.findByTestId('mot-de-passe-provisoire')).toHaveTextContent('K7m2Qp9xZa')

    await u.type(within(fiche).getByLabelText('Motif de suspension'), 'Impayé')
    await u.click(suspendre)
    await waitFor(() =>
      expect(requetes.find((r) => r.chemin.endsWith('/suspension'))?.corps).toEqual({ motif: 'Impayé' }),
    )
  })

  it('affiche les indicateurs du pilote', async () => {
    dejaConnecte(ADMIN)
    window.location.hash = '/plateforme/indicateurs'
    fauxServeur({
      'GET plateforme/indicateurs': {
        jour: '2026-12-13',
        boutiques: { total: 4, essai: 3, active: 1, suspendue: 0 },
        activation: { activees: 3, taux: 75.0 },
        jours_actifs_30j: { moyenne: 12.5, par_boutique: [] },
        retention_30j: { eligibles: 2, retenues: 1, taux: 50.0 },
        actives_7j: 3,
        par_jour: [
          { jour: '2026-12-12', ventes: 10, rejets: 0, boutiques_actives: 2 },
          { jour: '2026-12-13', ventes: 14, rejets: 1, boutiques_actives: 3 },
        ],
        erreurs_synchro_30j: 1,
      },
    })
    demarrer()
    expect(await screen.findByText('75 %')).toBeInTheDocument()
    expect(screen.getByText('12,5')).toBeInTheDocument()
    expect(screen.getByText('1 / 2 boutiques de plus de 30 jours')).toBeInTheDocument()
  })

  it('un utilisateur non admin ne peut pas ouvrir l’espace plateforme par l’adresse', async () => {
    dejaConnecte(GERANT)
    window.location.hash = '/plateforme/boutiques'
    fauxServeur({})
    demarrer()
    expect(await screen.findByText(/Bonjour Awa Traoré/)).toBeInTheDocument()
    expect(screen.queryByRole('heading', { name: 'Boutiques' })).not.toBeInTheDocument()
  })
})

describe('graphique en colonnes', () => {
  const points = [
    { cle: 'a', etiquette: 'lun', valeur: 1000, detail: '1 vente' },
    { cle: 'b', etiquette: 'mar', valeur: 3000, detail: '2 ventes' },
  ]

  it('écrit la valeur de la dernière colonne et propose la vue tableau', async () => {
    const u = userEvent.setup()
    render(<Colonnes titre="Ventes" points={points} formater={(v) => `${v} F`} />)
    expect(screen.getByText('3000 F')).toBeInTheDocument()
    await u.click(screen.getByRole('button', { name: /tableau/i }))
    const tableau = screen.getByRole('table')
    expect(within(tableau).getByText('1000 F')).toBeInTheDocument()
    expect(within(tableau).getByText('lun')).toBeInTheDocument()
  })
})
