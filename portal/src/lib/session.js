import { reactive } from 'vue';
import { readUserPermissions, customEndpoint } from '@directus/sdk';
import { directus } from './directus.js';
import { collectionLabel } from './fields.js';
import { applyBranding } from './branding.js';

// Branding comes from the project settings (Settings > Project & Appearance), via /server/info.
export const config = reactive({
	title: 'Portail',
	descriptor: '',
	logo: null, // asset URL
	color: null,
	foreground: null, // asset URL
	background: null, // asset URL
	note: '',
	groupLabel: 'Menu', // name of the portal folder in the Studio
});

export const session = reactive({
	ready: false,
	user: null,
	collections: [], // [{ collection, label, note, canCreate, canRead, createFields }]
	collectionsError: '',
});

const asset = (id) => (id ? `/assets/${id}` : null);

export async function loadConfig() {
	const [portal, info] = await Promise.all([
		fetch(`${import.meta.env.BASE_URL}config.json`).then((r) => (r.ok ? r.json() : {})).catch(() => ({})),
		fetch('/server/info').then((r) => (r.ok ? r.json() : {})).catch(() => ({})),
	]);
	const project = info?.data?.project || {};
	Object.assign(config, {
		title: portal.title || project.project_name || config.title,
		descriptor: project.project_descriptor || '',
		logo: asset(project.project_logo),
		color: project.project_color || null,
		foreground: asset(project.public_foreground),
		background: asset(project.public_background),
		note: project.public_note || '',
	});
	applyBranding(project, config.title);
}

export async function restoreSession() {
	if (session.ready) return session.user;
	try {
		await loadUser();
	} catch {
		session.user = null;
	}
	session.ready = true;
	return session.user;
}

async function loadUser() {
	// Own profile through the portal endpoint: works whatever the role's policies.
	session.user = await directus.request(customEndpoint({ path: '/portal/api/me', method: 'GET' }));
	await loadCollections();
}

// Collections in the portal folder (listed by the portal endpoint) that the user may create in or read.
async function loadCollections() {
	session.collectionsError = '';
	try {
		const [{ group, collections }, permissions] = await Promise.all([
			directus.request(customEndpoint({ path: '/portal/api/collections', method: 'GET' })),
			directus.request(readUserPermissions()).catch(() => ({})),
		]);
		if (group) config.groupLabel = collectionLabel(group);
		session.collections = collections
			.map((c) => ({
				collection: c.collection,
				label: collectionLabel(c),
				note: c.meta?.note || '',
				sort: c.meta?.sort ?? 0,
				canCreate: (permissions[c.collection]?.create?.access ?? 'none') !== 'none',
				canRead: (permissions[c.collection]?.read?.access ?? 'none') !== 'none',
				canUpdate: (permissions[c.collection]?.update?.access ?? 'none') !== 'none',
				canDelete: (permissions[c.collection]?.delete?.access ?? 'none') !== 'none',
				createFields: permissions[c.collection]?.create?.fields ?? ['*'],
				updateFields: permissions[c.collection]?.update?.fields ?? ['*'],
			}))
			.filter((f) => f.canCreate || f.canRead)
			.sort((a, b) => a.sort - b.sort || a.label.localeCompare(b.label));
	} catch {
		session.collections = [];
		session.collectionsError = 'Impossible de charger le menu.';
	}
}

export async function login(email, password) {
	await directus.login({ email, password }, { mode: 'session' });
	await loadUser();
	session.ready = true;
}

export async function logout() {
	try {
		await directus.logout({ mode: 'session' });
	} finally {
		session.user = null;
		session.collections = [];
	}
}

export function initials(user) {
	const first = user?.first_name?.trim()?.charAt(0) || '';
	const last = user?.last_name?.trim()?.charAt(0) || '';
	return (first + last || user?.email?.charAt(0) || '?').toUpperCase();
}

// The signed-in user's avatar, served by the portal endpoint (no permission on directus_files needed).
export function avatarUrl(user) {
	return user?.avatar ? `/portal/api/me/avatar?v=${user.avatar}` : null;
}

export function displayName(user) {
	return [user?.first_name, user?.last_name].filter(Boolean).join(' ') || user?.email || 'Mon compte';
}
