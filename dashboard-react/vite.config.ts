import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import { resolve } from 'node:path';

// React is embedded into the existing Noventra page as a single browser bundle.
// This does NOT replace index.html, GitHub Pages, Supabase or n8n.
export default defineConfig({
  plugins: [react()],
  build: {
    outDir: '../modules',
    emptyOutDir: false,
    cssCodeSplit: false,
    lib: {
      entry: resolve(__dirname, 'src/bridge.tsx'),
      name: 'NoventraDashboard',
      formats: ['iife'],
      fileName: () => 'react-dashboard.js',
      cssFileName: 'react-dashboard'
    }
  }
});
