import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { VitePWA } from 'vite-plugin-pwa'

export default defineConfig({
  plugins: [react(), VitePWA({
    registerType: 'autoUpdate',
    includeAssets: ['icons/icon-192.png', 'icons/icon-512.png'],
    workbox: { globPatterns: ['**/*.{js,css,html,ico,png,svg,webmanifest,txt,woff,woff2}'] },
    manifest: {
      name: 'Project Planner',
      short_name: 'Planner',
      description: 'Plan projects, checklists and tasks offline.',
      display: 'standalone',
      theme_color: '#000000',
      background_color: '#ffffff',
      icons: [
        { src: '/icons/icon-192.png', sizes: '192x192', type: 'image/png' },
        { src: '/icons/icon-512.png', sizes: '512x512', type: 'image/png' },
      ],
    },
  })],
})
