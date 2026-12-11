// Serves the portal at /portal: a Vue app where users without Studio access (so without a
// seat) work on the collections of one Studio folder, as their role allows.
// The Vue app lives in /portal at the repository root and builds into ./dist
// (see portal/vite.config.js). This file has no build step.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Readable } from 'node:stream';

// The portal shows the collections inside this Studio folder (see docs/guides/portal.md).
const GROUP = 'portal';

// The signed-in user's own profile is handled here, so it works whatever the role's policies:
// like the Studio, where every user can edit their own profile.
const PROFILE_READ = ['id', 'first_name', 'last_name', 'email', 'avatar', 'location', 'title'];
const PROFILE_WRITE = ['first_name', 'last_name', 'email', 'location', 'title', 'password'];
const AVATAR_TYPES = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' };
const AVATAR_MAX_BYTES = 2 * 1024 * 1024;

// Studio module bar used when the project never customized it (Directus 12 defaults).
const DEFAULT_MODULE_BAR = [
	{ type: 'module', id: 'content', enabled: true },
	{ type: 'module', id: 'visual', enabled: false },
	{ type: 'module', id: 'users', enabled: true },
	{ type: 'module', id: 'files', enabled: true },
	{ type: 'module', id: 'insights', enabled: true },
	{ type: 'module', id: 'flows', enabled: true },
	{ type: 'module', id: 'deployments', enabled: false },
	{ type: 'link', id: 'docs', name: 'Documentation', url: 'https://directus.com/docs', icon: 'help', enabled: true },
	{ type: 'module', id: 'settings', enabled: true, locked: true },
];
const STUDIO_LINK_ID = 'portal';

const DIST = path.join(path.dirname(fileURLToPath(import.meta.url)), 'dist');
const INDEX = path.join(DIST, 'index.html');

export default {
	id: 'portal',
	handler: (router, { env, services, getSchema, database, logger }) => {
		// Adds a "Portail" link to the Studio module bar (Settings > Project Settings > Module Bar) on
		// startup, so Studio users can reach the portal. Keeps its URL in step with PUBLIC_URL (so each
		// environment gets its own), and leaves alone a link to /portal that someone added by hand.
		// PORTAL_STUDIO_LINK=false turns it off (an existing link then stays, remove it in the Studio).
		async function ensureStudioLink() {
			const base = String(env.PUBLIC_URL || '').replace(/\/+$/, '');
			if (String(env.PORTAL_STUDIO_LINK ?? 'true') === 'false' || !/^https?:\/\//.test(base)) return;
			const url = `${base}/portal`;
			const settings = new services.SettingsService({ schema: await getSchema(), knex: database });
			const current = await settings.readSingleton({ fields: ['module_bar'] });
			let bar = current?.module_bar;
			if (typeof bar === 'string') bar = JSON.parse(bar);
			bar = Array.isArray(bar) ? bar : DEFAULT_MODULE_BAR;

			const ours = bar.find((m) => m.type === 'link' && m.id === STUDIO_LINK_ID);
			if (ours?.url === url) return;
			if (!ours && bar.some((m) => m.type === 'link' && /\/portal\/?$/.test(m.url || ''))) return;
			const next = ours
				? bar.map((m) => (m === ours ? { ...m, url } : m))
				: [{ type: 'link', id: STUDIO_LINK_ID, name: 'Portail', url, icon: 'desktop_windows', enabled: true }, ...bar];
			await settings.upsertSingleton({ module_bar: next });
			logger.info(`[portal] Studio module bar: link to ${url} ${ours ? 'updated' : 'added'}`);
		}
		setTimeout(() => ensureStudioLink().catch((err) => logger.warn(err, '[portal] could not add the Studio link')), 0);

		// Runtime settings the app reads on boot (no rebuild needed to change them).
		// Branding (name, logo, color...) comes from the project settings via /server/info.
		router.get('/config.json', (_req, res) => {
			res.set('Cache-Control', 'no-cache');
			res.json({ title: env.PORTAL_TITLE || null });
		});

		// Users without App Access can't read /collections or /fields, so the portal reads the
		// data model here, limited to signed-in users and to the collections in the portal folder.
		// What a user may actually create or read is still enforced by Directus on /items.
		const requireUser = (req, res, next) => (req.accountability?.user ? next() : res.status(401).json({ errors: [{ message: 'Not signed in.', extensions: { code: 'UNAUTHORIZED' } }] }));

		async function portalFolder() {
			const schema = await getSchema();
			// No accountability: reads as the system, then filtered to the portal folder.
			const all = await new services.CollectionsService({ schema, knex: database }).readByQuery();
			return {
				folder: all.find((c) => c.collection === GROUP) || null,
				collections: all.filter((c) => c.meta?.group === GROUP && c.schema),
			};
		}

		const publicMeta = (c) => ({ collection: c.collection, meta: { translations: c.meta?.translations, note: c.meta?.note, sort: c.meta?.sort, icon: c.meta?.icon } });

		router.get('/api/collections', requireUser, async (_req, res) => {
			try {
				const { folder, collections } = await portalFolder();
				res.json({ data: { group: folder && publicMeta(folder), collections: collections.map(publicMeta) } });
			} catch (err) {
				logger.error(err, '[portal] listing collections failed');
				res.status(500).json({ errors: [{ message: 'Could not list the collections.' }] });
			}
		});

		router.get('/api/collections/:collection/fields', requireUser, async (req, res) => {
			try {
				const { collections } = await portalFolder();
				if (!collections.some((c) => c.collection === req.params.collection)) return res.status(404).json({ errors: [{ message: 'Unknown collection.' }] });
				const schema = await getSchema();
				const fields = await new services.FieldsService({ schema, knex: database }).readAll(req.params.collection);
				res.json({ data: fields.map(({ field, type, meta, schema: s }) => ({ field, type, meta, schema: s && { is_primary_key: s.is_primary_key, has_auto_increment: s.has_auto_increment, default_value: s.default_value, max_length: s.max_length, is_nullable: s.is_nullable } })) });
			} catch (err) {
				logger.error(err, '[portal] reading fields failed');
				res.status(500).json({ errors: [{ message: 'Could not read the fields.' }] });
			}
		});

		const inFolder = async (collection) => (await portalFolder()).collections.some((c) => c.collection === collection);
		const unknown = (res) => res.status(404).json({ errors: [{ message: 'Unknown collection.' }] });

		// List layout set in the Studio (Settings > Presets & Bookmarks): columns and sort of the table
		// layout. The most specific default preset wins: the user's own, then their role's, then global.
		router.get('/api/collections/:collection/layout', requireUser, async (req, res) => {
			try {
				const { collection } = req.params;
				if (!(await inFolder(collection))) return unknown(res);
				const { user, role } = req.accountability;
				const presets = await database('directus_presets').select('user', 'role', 'layout', 'layout_query').where({ collection }).whereNull('bookmark');
				const rank = (p) => (p.user === user ? 0 : p.user === null && role && p.role === role ? 1 : p.user === null && p.role === null ? 2 : null);
				const preset = presets.filter((p) => rank(p) !== null).sort((a, b) => rank(a) - rank(b))[0];
				let query = preset?.layout_query;
				if (typeof query === 'string') query = JSON.parse(query);
				const tabular = query?.tabular || {};
				res.json({ data: { fields: Array.isArray(tabular.fields) ? tabular.fields : null, sort: Array.isArray(tabular.sort) ? tabular.sort : null } });
			} catch (err) {
				logger.error(err, '[portal] reading the layout failed');
				res.status(500).json({ errors: [{ message: 'Could not read the layout.' }] });
			}
		});

		// Names (and avatars) of the users in "user created" / "user updated" fields. Users without
		// a policy on directus_users can't read them, so the portal returns them here, but only for
		// users that appear in items the signed-in user may read in that collection.
		async function visibleUsers(req, collection, ids) {
			const schema = await getSchema();
			const userFields = Object.values(schema.collections[collection]?.fields || {})
				.filter((f) => (f.special || []).some((s) => s === 'user-created' || s === 'user-updated'))
				.map((f) => f.field);
			if (!userFields.length || !ids.length) return [];
			const items = new services.ItemsService(collection, { schema, knex: database, accountability: req.accountability });
			const found = new Set();
			for (const field of userFields) {
				// Throws if the user may not read that field: then its users stay hidden.
				const rows = await items.readByQuery({ fields: [field], filter: { [field]: { _in: ids } }, limit: -1 }).catch(() => []);
				rows.forEach((r) => r[field] && found.add(r[field]));
			}
			return [...found];
		}

		router.get('/api/collections/:collection/users', requireUser, async (req, res) => {
			try {
				const { collection } = req.params;
				if (!(await inFolder(collection))) return unknown(res);
				const ids = String(req.query.ids || '').split(',').filter(Boolean).slice(0, 200);
				const allowed = await visibleUsers(req, collection, ids);
				const data = allowed.length ? await (await users()).readMany(allowed, { fields: ['id', 'first_name', 'last_name', 'email', 'avatar'] }) : [];
				res.json({ data: data.map(({ email, ...u }) => ({ ...u, email: u.first_name || u.last_name ? null : email })) });
			} catch (err) {
				fail(res, err, 'read the users');
			}
		});

		router.get('/api/collections/:collection/users/:id/avatar', requireUser, async (req, res) => {
			try {
				const { collection, id } = req.params;
				if (!(await inFolder(collection))) return unknown(res);
				if (!(await visibleUsers(req, collection, [id])).length) return res.sendStatus(404);
				await sendAvatar(res, id);
			} catch (err) {
				fail(res, err, 'read the avatar');
			}
		});

		// --- Own profile ------------------------------------------------------------------------
		// Elevated copy of the user's own accountability: no permission check, but Directus still knows
		// the session, so changing the email or password logs out the user's other sessions, not this one.
		const users = async (req) =>
			new services.UsersService({ schema: await getSchema(), knex: database, accountability: req && { ...req.accountability, admin: true } });
		const fail = (res, err, what) => {
			const status = err?.status || 500;
			if (status >= 500) logger.error(err, `[portal] ${what} failed`);
			res.status(status).json({ errors: [{ message: status < 500 && err?.message ? err.message : `Could not ${what}.`, extensions: { code: err?.code } }] });
		};

		// studio: the user has App (or Admin) Access, so the portal can link to the Studio.
		const withStudio = (req, user) => ({ ...user, studio: Boolean(req.accountability.admin || req.accountability.app) });

		router.get('/api/me', requireUser, async (req, res) => {
			try {
				res.json({ data: withStudio(req, await (await users()).readOne(req.accountability.user, { fields: PROFILE_READ })) });
			} catch (err) {
				fail(res, err, 'read the profile');
			}
		});

		router.patch('/api/me', requireUser, async (req, res) => {
			try {
				const body = req.body || {};
				const data = Object.fromEntries(PROFILE_WRITE.filter((k) => k in body).map((k) => [k, body[k]]));
				if (!data.password) delete data.password;
				// The avatar is only set through POST /api/me/avatar; here it can only be removed.
				if (body.avatar === null) data.avatar = null;
				const service = await users(req);
				await service.updateOne(req.accountability.user, data);
				res.json({ data: withStudio(req, await service.readOne(req.accountability.user, { fields: PROFILE_READ })) });
			} catch (err) {
				fail(res, err, 'save the profile');
			}
		});

		// Body: { name, type, data } with data in base64 (the app sends a small resized image).
		router.post('/api/me/avatar', requireUser, async (req, res) => {
			try {
				const { name, type, data } = req.body || {};
				const ext = AVATAR_TYPES[type];
				const buffer = typeof data === 'string' ? Buffer.from(data, 'base64') : null;
				if (!ext || !buffer?.length) return res.status(400).json({ errors: [{ message: 'Unsupported image.' }] });
				if (buffer.length > AVATAR_MAX_BYTES) return res.status(400).json({ errors: [{ message: 'Image too large.' }] });

				const schema = await getSchema();
				const storage = String(env.STORAGE_LOCATIONS || 'local').split(',')[0].trim();
				const id = await new services.FilesService({ schema, knex: database }).uploadOne(Readable.from(buffer), {
					storage,
					type,
					filename_download: `${String(name || 'avatar').replace(/\.[^.]+$/, '')}.${ext}`,
					title: 'Avatar',
					uploaded_by: req.accountability.user,
				});
				const service = await users(req);
				await service.updateOne(req.accountability.user, { avatar: id });
				res.json({ data: withStudio(req, await service.readOne(req.accountability.user, { fields: PROFILE_READ })) });
			} catch (err) {
				fail(res, err, 'save the avatar');
			}
		});

		router.get('/api/me/avatar', requireUser, async (req, res) => {
			try {
				await sendAvatar(res, req.accountability.user);
			} catch (err) {
				fail(res, err, 'read the avatar');
			}
		});

		async function sendAvatar(res, userId) {
			const schema = await getSchema();
			const user = await (await users()).readOne(userId, { fields: ['avatar'] });
			if (!user?.avatar) return res.sendStatus(404);
			const { stream, file } = await new services.AssetsService({ schema, knex: database }).getAsset(user.avatar, { transformationParams: {} });
			res.set('Content-Type', file.type || 'application/octet-stream');
			res.set('Cache-Control', 'private, max-age=300');
			stream.on('error', () => res.destroy());
			stream.pipe(res);
		}

		router.use((req, res, next) => {
			if (req.method !== 'GET' && req.method !== 'HEAD') return next();
			if (req.path.startsWith('/api/')) return res.sendStatus(404);

			// /portal → /portal/ so the app's base path matches.
			if (req.path === '/' && !req.originalUrl.split('?')[0].endsWith('/')) {
				const query = req.originalUrl.includes('?') ? req.originalUrl.slice(req.originalUrl.indexOf('?')) : '';
				return res.redirect(301, req.baseUrl + '/' + query);
			}

			if (!fs.existsSync(INDEX)) {
				return res.status(503).type('text/plain').send('Portal not built: run `make portal-build`.');
			}

			const requested = path.resolve(DIST, '.' + decodeURIComponent(req.path));
			if (!requested.startsWith(DIST + path.sep) && requested !== DIST) return res.sendStatus(404);

			if (req.path !== '/' && fs.existsSync(requested) && fs.statSync(requested).isFile()) {
				// Vite puts hashed files in assets/: safe to cache forever.
				res.set('Cache-Control', req.path.startsWith('/assets/') ? 'public, max-age=31536000, immutable' : 'no-cache');
				return res.sendFile(requested);
			}

			// A missing file with an extension is a real 404; any other path is an app route.
			if (path.extname(req.path)) return res.sendStatus(404);

			res.set('Cache-Control', 'no-cache');
			return res.sendFile(INDEX);
		});
	},
};
