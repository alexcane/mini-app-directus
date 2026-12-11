<script setup>
import { computed, onMounted, reactive, ref } from 'vue';
import { customEndpoint } from '@directus/sdk';
import { directus, errorMessage } from '../lib/directus.js';
import { session, avatarUrl } from '../lib/session.js';
import UserIcon from '../components/UserIcon.vue';

const me = (method = 'GET', body) => directus.request(customEndpoint({ path: '/portal/api/me', method, body: body && JSON.stringify(body) }));

// Square crop resized to 256 px, sent as base64 JPEG (a few dozen KB).
async function resizeAvatar(file) {
	const bitmap = await createImageBitmap(file);
	const size = Math.min(bitmap.width, bitmap.height);
	const canvas = document.createElement('canvas');
	canvas.width = canvas.height = 256;
	canvas.getContext('2d').drawImage(bitmap, (bitmap.width - size) / 2, (bitmap.height - size) / 2, size, size, 0, 0, 256, 256);
	return canvas.toDataURL('image/jpeg', 0.88).split(',')[1];
}

const form = reactive({ first_name: '', last_name: '', email: '', location: '', title: '' });
const initial = reactive({});
const password = ref('');
const confirm = ref('');
const currentPassword = ref('');
const avatar = ref(null); // file id
const avatarPreview = ref(null); // object URL of a file picked but not saved yet
const avatarFile = ref(null);
const avatarFailed = ref(false);
const loading = ref(true);
const saving = ref(false);
const error = ref('');
const saved = ref(false);
// The server asks for the current password before changing the email or the password.
const needsCurrentPassword = computed(() => Boolean(password.value) || (!loading.value && form.email !== (initial.email ?? '')));

onMounted(async () => {
	try {
		const user = await me();
		for (const key of Object.keys(form)) form[key] = user[key] ?? '';
		Object.assign(initial, form);
		avatar.value = user.avatar ?? null;
	} catch (err) {
		error.value = errorMessage(err);
	} finally {
		loading.value = false;
	}
});

function pickAvatar(event) {
	const file = event.target.files?.[0];
	if (!file) return;
	avatarFile.value = file;
	avatarPreview.value = URL.createObjectURL(file);
	avatarFailed.value = false;
}

function removeAvatar() {
	avatarFile.value = null;
	avatarPreview.value = null;
	avatar.value = null;
}

async function save() {
	error.value = '';
	saved.value = false;
	if (password.value && password.value !== confirm.value) {
		error.value = 'Les deux mots de passe ne correspondent pas.';
		return;
	}
	saving.value = true;
	try {
		// Only what changed: Directus logs out the user's other sessions when the email changes.
		const payload = Object.fromEntries(Object.entries(form).filter(([k, v]) => v !== (initial[k] ?? '')));
		if (password.value) payload.password = password.value;
		if (needsCurrentPassword.value) payload.current_password = currentPassword.value;
		if (!avatarFile.value && !avatar.value) payload.avatar = null;
		let user = await me('PATCH', payload);

		if (avatarFile.value) {
			const data = await resizeAvatar(avatarFile.value);
			user = await directus.request(
				customEndpoint({ path: '/portal/api/me/avatar', method: 'POST', body: JSON.stringify({ name: avatarFile.value.name, data }) }),
			);
		}
		Object.assign(session.user, user);
		for (const key of Object.keys(form)) form[key] = user[key] ?? '';
		Object.assign(initial, form);
		avatar.value = user.avatar ?? null;
		avatarFile.value = null;
		avatarPreview.value = null;
		password.value = '';
		confirm.value = '';
		currentPassword.value = '';
		saved.value = true;
	} catch (err) {
		error.value = errorMessage(err);
	} finally {
		saving.value = false;
	}
}

const currentAvatar = () => avatarPreview.value || (!avatarFailed.value && avatarUrl({ avatar: avatar.value }));
</script>

<template>
	<h1>Mon profil</h1>
	<p v-if="loading" class="muted">Chargement…</p>
	<form v-else class="card dyn-form" @submit.prevent="save">
		<div class="profile-avatar">
			<span class="avatar avatar-lg">
				<img v-if="currentAvatar()" :src="currentAvatar()" alt="" @error="avatarFailed = true" />
				<UserIcon v-else />
			</span>
			<div class="profile-avatar-actions">
				<label class="btn btn-ghost btn-sm">
					Changer l'avatar
					<input type="file" accept="image/*" hidden @change="pickAvatar" />
				</label>
				<button v-if="avatar || avatarPreview" type="button" class="btn btn-ghost btn-sm" @click="removeAvatar">Retirer</button>
			</div>
		</div>

		<div class="grid">
			<label class="field span-1">
				<span>Prénom</span>
				<input v-model="form.first_name" type="text" autocomplete="given-name" />
			</label>
			<label class="field span-1">
				<span>Nom</span>
				<input v-model="form.last_name" type="text" autocomplete="family-name" />
			</label>
			<label class="field span-1">
				<span>Email</span>
				<input v-model="form.email" type="email" autocomplete="email" required />
			</label>
			<label class="field span-1">
				<span>Emplacement</span>
				<input v-model="form.location" type="text" />
			</label>
			<label class="field span-2">
				<span>Titre</span>
				<input v-model="form.title" type="text" />
			</label>

			<h3 class="span-2 divider">Mot de passe</h3>
			<label class="field span-1">
				<span>Nouveau mot de passe</span>
				<input v-model="password" type="password" autocomplete="new-password" minlength="8" placeholder="Laisser vide pour ne pas changer" />
			</label>
			<label class="field span-1">
				<span>Confirmation</span>
				<input v-model="confirm" type="password" autocomplete="new-password" minlength="8" :required="Boolean(password)" />
			</label>
			<label v-if="needsCurrentPassword" class="field span-2">
				<span>Mot de passe actuel</span>
				<input v-model="currentPassword" type="password" autocomplete="current-password" required placeholder="Requis pour changer l’email ou le mot de passe" />
			</label>
		</div>

		<p v-if="error" class="alert alert-error">{{ error }}</p>
		<p v-if="saved" class="alert alert-success">Profil enregistré.</p>
		<button class="btn btn-primary" :disabled="saving">{{ saving ? 'Enregistrement…' : 'Enregistrer' }}</button>
	</form>
</template>
