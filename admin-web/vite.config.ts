import react from '@vitejs/plugin-react'
import { defineConfig } from 'vitest/config'

// En développement, /api est relayé vers Django : la console et l'API partagent la même
// origine, comme en production derrière le même nom de domaine (pas de CORS à ouvrir).
export default defineConfig({
  plugins: [react()],
  server: {
    proxy: { '/api': process.env.API_CIBLE ?? 'http://127.0.0.1:8000' },
  },
  test: {
    environment: 'jsdom',
    setupFiles: ['./src/test/preparation.ts'],
  },
})
