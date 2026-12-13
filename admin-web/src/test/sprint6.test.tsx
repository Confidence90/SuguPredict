import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import App from '../App'
import { FournisseurSession } from '../session'
import { fauxServeur, GERANT, JETONS, type Requete } from './serveur'

function ouvrir(chemin: string, permissions: string[]) {
  sessionStorage.setItem('sugupredict.jetons', JSON.stringify(JETONS))
  sessionStorage.setItem(
    'sugupredict.session',
    JSON.stringify({
      utilisateur: GERANT,
      adhesions: [],
      espace: {
        boutique: { id: 'b1', nom: 'Boutique Awa', statut: 'active', fin_essai: null },
        membre: { id: 'm1', role: 'gerant' },
        permissions,
      },
    }),
  )
  window.location.hash = chemin
  return render(
    <FournisseurSession>
      <App />
    </FournisseurSession>,
  )
}

const ligne = (nom: string, statut: string, extra = {}) => ({
  produit: nom,
  nom,
  unite: 'piece',
  quantite: '3.000',
  demande_jour: '1.000',
  jours_restants: 3,
  fournisseur: null,
  delai_jours: 3,
  a_commander: '7.000',
  cout_estime: 2800,
  statut,
  confiance: 'normale',
  ...extra,
})

beforeEach(() => {
  window.location.hash = ''
})
afterEach(() => vi.unstubAllGlobals())

describe('à commander (prévision)', () => {
  it('liste les produits à commander et change la couverture', async () => {
    const { requetes } = fauxServeur({
      'GET rapports/reapprovisionnement': (r: Requete) => ({
        jour: '2026-12-13',
        couverture_jours: Number(r.parametres.get('couverture')),
        methode: 'Demande : moyenne des ventes…',
        produits: [
          ligne('Lait', 'urgent'),
          ligne('Eau', 'suffisant', { jours_restants: null, a_commander: '0.000', cout_estime: 0 }),
          ligne('Riz', 'a_prevoir', { confiance: 'faible', fournisseur: 'Grossiste Kati', delai_jours: 5 }),
        ],
        resume: { a_commander: 2, ruptures: 0, cout_estime: 5600 },
        avertissement: 'Estimation de gestion, pas une comptabilité certifiée.',
      }),
    })
    const u = userEvent.setup()
    ouvrir('/commandes', ['rapports.consulter'])
    expect(await screen.findByRole('heading', { name: 'À commander' })).toBeInTheDocument()
    const tableau = screen.getByRole('table')
    expect(within(tableau).getByText('Lait')).toBeInTheDocument()
    expect(within(tableau).queryByText('Eau')).not.toBeInTheDocument()
    expect(within(tableau).getByText("Peu d'historique : à vérifier")).toBeInTheDocument()
    expect(within(tableau).getByText('livre en 5 j')).toBeInTheDocument()
    expect(screen.getByText(/Estimation de gestion/)).toBeInTheDocument()

    await u.click(screen.getByLabelText('Montrer aussi les produits suffisants'))
    expect(within(tableau).getByText('Eau')).toBeInTheDocument()

    await u.click(screen.getByRole('button', { name: '14 jours' }))
    await waitFor(() =>
      expect(requetes.filter((r) => r.chemin === 'rapports/reapprovisionnement').at(-1)?.parametres.get('couverture')).toBe('14'),
    )
  })
})

describe('import du catalogue', () => {
  it('vérifie d’abord, puis importe', async () => {
    const { requetes } = fauxServeur({
      'POST produits/import': (r: Requete) => {
        const essai = r.parametres.get('essai') === '1'
        return {
          essai,
          importes: 2,
          erreurs: [{ ligne: 4, nom: 'Savon', motif: 'unite : Unité « tonneau » inconnue' }],
          categories_creees: ['Céréales'],
          produits: [],
        }
      },
    })
    const u = userEvent.setup()
    ouvrir('/import', ['catalogue.modifier'])
    const verifier = await screen.findByRole('button', { name: 'Vérifier' })
    expect(verifier).toBeDisabled()
    await u.upload(screen.getByLabelText('Fichier CSV'), new File(['nom;unite;prix_vente\n'], 'cat.csv', { type: 'text/csv' }))
    await u.click(verifier)

    expect(await screen.findByText('Résultat de la vérification')).toBeInTheDocument()
    expect(screen.getByText(/tonneau/)).toBeInTheDocument()
    expect(screen.getByText(/Nouvelles catégories : Céréales/)).toBeInTheDocument()
    expect(requetes[0].parametres.get('essai')).toBe('1')
    expect(requetes[0].estFormulaire).toBe(true)

    await u.click(screen.getByRole('button', { name: 'Importer 2 produit(s)' }))
    expect(await screen.findByText('Import terminé')).toBeInTheDocument()
    expect(requetes[1].parametres.get('essai')).toBeNull()
  })

  it('la rubrique n’apparaît qu’avec le droit de modifier le catalogue', async () => {
    fauxServeur({})
    ouvrir('/import', ['audit.consulter'])
    expect(await screen.findByRole('link', { name: 'Journal' })).toBeInTheDocument()
    expect(screen.queryByRole('link', { name: 'Importer le catalogue' })).not.toBeInTheDocument()
  })
})
