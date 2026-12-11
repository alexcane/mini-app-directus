<script setup>
import AuthLayout from '../components/AuthLayout.vue';
import { ref } from 'vue';
import { passwordRequest } from '@directus/sdk';
import { directus, errorMessage } from '../lib/directus.js';

const email = ref('');
const sent = ref(false);
const error = ref('');
const loading = ref(false);

async function submit() {
	error.value = '';
	loading.value = true;
	try {
		const resetUrl = new URL(`${import.meta.env.BASE_URL}reset`, window.location.origin).href;
		await directus.request(passwordRequest(email.value.trim(), resetUrl));
		sent.value = true;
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
		<h1>Mot de passe oublié</h1>
		<template v-if="!sent">
			<p class="muted">Indiquez votre email, vous recevrez un lien pour choisir un nouveau mot de passe.</p>
			<label class="field">
				<span>Email</span>
				<input v-model="email" type="email" autocomplete="username" required />
			</label>
			<p v-if="error" class="alert alert-error">{{ error }}</p>
			<button class="btn btn-primary btn-block" :disabled="loading">Envoyer le lien</button>
		</template>
		<p v-else class="alert alert-success">Si un compte existe pour cet email, un lien vient de vous être envoyé.</p>
		<RouterLink :to="{ name: 'login' }" class="small link">Retour à la connexion</RouterLink>
	</form>
	</AuthLayout>
</template>
