import { defineConfig } from 'vite';
import vue from '@vitejs/plugin-vue';
import { fileURLToPath, URL } from 'node:url';

// Directus API used by `npm run dev` (proxied, so cookies stay same-origin).
const API = process.env.DIRECTUS_URL || 'http://localhost:8055';
const proxied = ['/auth', '/users', '/items', '/fields', '/collections', '/permissions', '/files', '/assets', '/server', '/portal/config.json'];

export default defineConfig({
	base: '/portal/',
	plugins: [vue()],
	resolve: {
		alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) },
	},
	build: {
		outDir: fileURLToPath(new URL('../extensions/directus-extension-portal/dist', import.meta.url)),
		emptyOutDir: true,
	},
	server: {
		proxy: Object.fromEntries(proxied.map((p) => [p, { target: API, changeOrigin: false }])),
	},
});
