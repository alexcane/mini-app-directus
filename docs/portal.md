# Portal (`/portal`)

A small Vue app served by Directus itself at `${PUBLIC_URL}/portal`. Users sign in with their
Directus account and work on the collections of one Studio folder, as their role allows
(create items through generated forms, list, edit and delete them), **without access to the Studio**,
so they don't use a seat (see [Directus licensing](https://directus.com/docs/licensing/overview):
only users with App Access or Admin Access count).

| Path | Role |
| --- | --- |
| `portal/` | Vue 3 + Vite source (Vue Router, `@directus/sdk`) |
| `extensions/directus-extension-portal/index.js` | Endpoint extension (no build step): serves `dist/` at `/portal`, plus `/portal/config.json`, `/portal/api/collections[/<collection>/fields]` and `/portal/api/me[/avatar]` |
| `extensions/directus-extension-portal/dist/` | Build output, **committed** so the server needs no Node.js |

## How it works

- Auth: `POST /auth/login` in **session** mode (httpOnly cookie, same origin, no CORS).
- The portal shows the collections inside the Studio folder `portal`. The folder's display name
  (its translation) is the menu title. Step by step: [Portal guide](guides/portal.md).
- Users without App Access get a 403 on `/collections` and `/fields`, so the endpoint lists the
  folder's collections and their fields itself, for signed-in users only and only inside that
  folder. The menu keeps those the user may `create` in or `read` (`GET /permissions/me`).
  Directus still enforces every permission on `/items`.
- `create` permission: a form generated from the fields (order, width half/full, required, note,
  placeholder, choices, translations in French first). `read` permission: an "Historique" table.
  Columns and sort of that table come from the collection's default table layout in the Studio
  (Settings > Presets & Bookmarks: the user's own, then their role's, then the global one; served
  by `/portal/api/collections/:c/layout`). Without one: `date_created` and the first form fields.
  "User created" / "User updated" columns show name and avatar (`/portal/api/collections/:c/users`,
  only for users found in items the signed-in user may read). Form fields follow the field order
  set in the Studio data model.
  `update` / `delete` permission: rows open an edit page (same form, prefilled, only changed
  fields are sent, limited to the fields the `update` permission allows) with a "Supprimer"
  button confirmed in two steps.
- Users with App or Admin Access also get an "Administration" menu entry (opens `/admin/users` in the same
  tab; flag `studio` returned by `/portal/api/me`). The way back is a "Portail" link in the Studio module bar,
  added on startup by the extension with the URL `${PUBLIC_URL}/portal` and kept in step with
  `PUBLIC_URL` (left alone if a link to `/portal` already exists; `PORTAL_STUDIO_LINK=false` to
  turn off). Studio module bar links always open in a new tab.
  in Settings > Project Settings > Module Bar.
- "Mon profil" (avatar and name in the menu footer): first and last name, email, location,
  title, avatar (resized to 256 px in the browser) and password. Served by the endpoint
  (`/portal/api/me`, `/portal/api/me/avatar`) for the signed-in user only, with a fixed list of
  fields, so it needs no permission in the role's policies. Changing the email or the password
  asks for the current password. The avatar must really be a JPEG, PNG or WebP (type read from
  the file, rejected if it doesn't decode), at most 700 KB, 10 uploads per 10 min per user; the
  previous avatar file is deleted. Avatars are only served as JPEG / PNG / WebP (an SVG set from
  the Studio is not shown), with `nosniff` and a sandbox CSP.

Supported field types: text, email (field name contains `email`), textarea / rich text / markdown
(plain textarea), integer, decimal, date, datetime, time, boolean, dropdown, radio, multiple
checkboxes, tags, single file, divider, notice. Hidden, readonly and auto fields (id,
`user_created`, `date_created`...) are skipped. **Not supported yet**: relations (m2o, o2m, m2m),
JSON, conditions on fields, Directus validation rules client-side (the API still enforces them).

## Branding

Read on every page load from `/server/info`, so a change in the Studio shows on the next refresh,
without a rebuild: project name and descriptor, logo, project color, favicon, public background,
foreground and note (sign-in page, animated dot grid when there is no background image), default
appearance (light, dark, auto), the user's avatar (initials when there is none) and the theme overrides' `primary`, `background`, `foreground`,
`borderColor` and `borderRadius`. `PORTAL_TITLE` overrides the project name if set.

## Set up

See the [Portal guide](guides/portal.md): folder, collections, policy, role and users.

## Commands

```bash
make portal-install   # npm ci in portal/
make portal-dev       # Vite dev server on http://localhost:5173/portal/ (proxies the API to :8055)
make portal-build     # build into the extension's dist/ (Directus reloads it in local)
```

After a build in prod, `make restart` (extensions auto-reload is off there).

## Settings (`.env`)

| Variable | Default | Role |
| --- | --- | --- |
| `PORTAL_TITLE` | project name | Overrides the title in the header and the browser tab |
| `PORTAL_STUDIO_LINK` | `true` | Adds / updates the "Portail" link in the Studio module bar on startup |

`PASSWORD_RESET_URL_ALLOW_LIST` and `USER_INVITE_URL_ALLOW_LIST` are set in `compose.yaml` from
`PUBLIC_URL`, so "Mot de passe oublié" and invitations sent with the invite URL
`${PUBLIC_URL}/portal/invite` land on the portal. Both need an email transport (`EMAIL_*`).

## Watch out

- A user whose role grants App Access uses a seat even if they only use the portal.
- `compose.prod.yaml` turns on the rate limiter (`RATE_LIMITER_ENABLED`, per IP, all routes), the
  email rate limiter and secure session cookies (`SESSION_COOKIE_SECURE`): prod must be served over
  HTTPS, or set `SESSION_COOKIE_SECURE=false` in `.env`. Failed logins also suspend a user after
  Settings > Login attempts (25 by default).
- `PUBLIC_URL` must match the URL users open, or reset and invite links break.
