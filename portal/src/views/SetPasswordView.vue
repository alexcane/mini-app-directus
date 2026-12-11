<script setup>
import AuthLayout from '../components/AuthLayout.vue';
import { computed, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { passwordReset, acceptUserInvite } from '@directus/sdk';
import { directus, errorMessage } from '../lib/directus.js';

const route = useRoute();
const router = useRouter();
const isInvite = computed(() => route.meta.mode === 'invite');
// Directus adds ?token=... to the link it emails.
const token = computed(() => (typeof route.query.token === 'string' ? route.query.token : ''));

const password = ref('');
const confirm = ref('');
const error = ref('');
const done = ref(false);
const loading = ref(false);

async function submit() {
	error.value = '';
	if (password.value !== confirm.value) {
		error.value = 'Les deux mots de passe ne correspondent pas.';
		return;
	}
	loading.value = true;
	try {
		const command = isInvite.value ? acceptUserInvite(token.value, password.value) : passwordReset(token.value, password.value);
		await directus.request(command);
		done.value = true;
		setTimeout(() => router.replace({ name: 'login' }), 2000);
	} catch (err) {
		error.value = errorMessage(err);
	} finally {
		loading.value = false;
	}
}
</script>

<template>
	<AuthLayout>
	<form class="auth-card" @submit.prevent="submit">
		<h1>{{ isInvite ? 'Activer votre compte' : 'Nouveau mot de passe' }}</h1>
		<p v-if="!token" class="alert alert-error">Lien invalide ou incomplet.</p>
		<template v-else-if="!done">
			<label class="field">
				<span>Mot de passe</span>
				<input v-model="password" type="password" autocomplete="new-password" minlength="8" required />
			</label>
			<label class="field">
				<span>Confirmation</span>
				<input v-model="confirm" type="password" autocomplete="new-password" minlength="8" required />
			</label>
			<p v-if="error" class="alert alert-error">{{ error }}</p>
			<button class="btn btn-primary btn-block" :disabled="loading">Valider</button>
		</template>
		<p v-else class="alert alert-success">C'est fait, vous pouvez vous connecter.</p>
		<RouterLink :to="{ name: 'login' }" class="small link">Retour à la connexion</RouterLink>
	</form>
	</AuthLayout>
</template>
