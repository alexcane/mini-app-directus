# Portal

Give users without Studio access (so without a seat) a space at `${PUBLIC_URL}/portal` where they
create, list, edit and delete items, on the collections you choose. How it works:
[Portal reference](../portal.md).

## 1. Create the `portal` folder

The portal only shows the collections inside this folder: it is the allow-list, and keeps
technical collections the role may need (reference tables, files...) out of the menu.

1. In the Studio, go to **Settings > Data Model**.
2. Create a folder (folder button next to the **+** that creates a collection), with the key
   **`portal`**.
3. Optional: in the folder's settings, add a translation, e.g. `fr-FR` → `Formulaires`. It is the
   menu title in the portal.

## 2. Put the collections in it

For each collection to expose:

1. Drag and drop it into the `portal` folder in the Data Model list, or set the folder as its
   parent in the collection's settings.
2. To show a history, add the *accountability* fields `user_created` and `date_created` (offered
   when the collection is created, or add them as fields later).
3. Field order, width (half / full), required, note, placeholder, choices and translations set in
   the Studio are used by the generated form.

To choose the columns of the portal list (and their order), open **Settings > Presets &
Bookmarks**, create a preset for the collection with scope *All* (or the portal role), layout
*Table*, and pick the columns, e.g. `user_created` and `date_created`. Form fields follow the
order of the fields in the data model.

## 3. Create the policy

**Settings > Access Policies**, new policy, e.g. `Portail`. **App Access and Admin Access must
stay off**, otherwise each user takes a seat.

| Collection | Permission | Settings |
| --- | --- | --- |
| each collection of the folder | `create` | the fields to fill in |
| each collection of the folder | `read` (for the list) | all items, or custom filter `user_created` *Equals* `$CURRENT_USER` to show only the user's own |
| each collection of the folder | `update` (optional) | the editable fields; same filter choice as `read` |
| each collection of the folder | `delete` (optional) | same filter choice as `read` |
| `directus_files` | `create` | only if a collection has a file field |

`create` gives a form, `read` gives a list. With `update` or `delete`, rows of the list open an
edit page with a "Supprimer" button (two-step confirmation). Leave `share` off: nothing in the
portal uses it, and permissions apply to the API, not only to the portal screens (a signed-in
user can call `/items` directly), so grant only what users really need.

Nothing is needed for the user's own profile (menu footer and "Mon profil": name, email,
location, title, avatar, password): the portal endpoint handles it for the signed-in user only,
as the Studio does for every user.

## 4. Create the role and the users

1. **Settings > User Roles**: new role (e.g. `Client`) with the `Portail` policy.
2. **User Directory**: create the users with that role, or invite them with the invite URL
   `${PUBLIC_URL}/portal/invite` (needs an email transport, `EMAIL_*`).

## 5. Check

Open `${PUBLIC_URL}/portal` and sign in as one of these users: the menu lists the collections of
the folder that the user may create in or read.

| Symptom | Cause |
| --- | --- |
| "Rien de disponible pour le moment." | No collection in the `portal` folder, or no `create` / `read` permission on them |
| "Pas d'accès à l'application" in the Studio | Expected: these users have no App Access, they use `/portal` |
