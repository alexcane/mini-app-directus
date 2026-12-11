import { createRouter, createWebHistory } from 'vue-router';
import { restoreSession, session } from './lib/session.js';

const routes = [
	{ path: '/login', name: 'login', component: () => import('./views/LoginView.vue'), meta: { public: true } },
	{ path: '/forgot', name: 'forgot', component: () => import('./views/ForgotPasswordView.vue'), meta: { public: true } },
	{ path: '/reset', name: 'reset', component: () => import('./views/SetPasswordView.vue'), meta: { public: true, mode: 'reset' } },
	{ path: '/invite', name: 'invite', component: () => import('./views/SetPasswordView.vue'), meta: { public: true, mode: 'invite' } },
	{ path: '/', name: 'home', component: () => import('./views/HomeView.vue') },
	{ path: '/c/:collection', name: 'items', component: () => import('./views/ItemsView.vue'), props: true },
	{ path: '/c/:collection/new', name: 'create', component: () => import('./views/CreateView.vue'), props: true },
	{ path: '/c/:collection/:id', name: 'edit', component: () => import('./views/EditView.vue'), props: true },
	{ path: '/profile', name: 'profile', component: () => import('./views/ProfileView.vue') },
	{ path: '/:pathMatch(.*)*', redirect: '/' },
];

// History mode: the endpoint serves index.html for any path under /portal/.
export const router = createRouter({
	history: createWebHistory(import.meta.env.BASE_URL),
	routes,
});

router.beforeEach(async (to) => {
	await restoreSession();
	if (!to.meta.public && !session.user) return { name: 'login', query: to.fullPath !== '/' ? { redirect: to.fullPath } : {} };
	if (to.name === 'login' && session.user) return { name: 'home' };
});

// After a redeploy, an open tab still runs the old build and asks for chunks that no longer
// exist: reload once on the target page instead of silently doing nothing.
router.onError((error, to) => {
	const missingChunk = /dynamically imported module|Importing a module script failed|error loading dynamically imported module/i.test(error?.message || '');
	if (!missingChunk) return;
	const key = 'portal:chunk-reload';
	if (sessionStorage.getItem(key) === to.fullPath) return;
	sessionStorage.setItem(key, to.fullPath);
	window.location.assign(router.resolve(to).href);
});
router.afterEach(() => sessionStorage.removeItem('portal:chunk-reload'));
