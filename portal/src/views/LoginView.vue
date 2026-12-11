<script setup>
import AuthLayout from '../components/AuthLayout.vue';
import { ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { login } from '../lib/session.js';
import { errorMessage } from '../lib/directus.js';

const route = useRoute();
const router = useRouter();
const email = ref('');
const password = ref('');
const error = ref('');
const loading = ref(false);

async function submit() {
	error.value = '';
	loading.value = true;
	try {
		await login(email.value.trim(), password.value);
		const redirect = typeof route.query.redirect === 'string' && route.query.redirect.startsWith('/') ? route.query.redirect : '/';
		router.replace(redirect);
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
		<h1>Se connecter</h1>
		<label class="field">
			<span>Email</span>
			<input v-model="email" type="email" autocomplete="username" required />
		</label>
		<label class="field">
			<span>Mot de passe</span>
			<input v-model="password" type="password" autocomplete="current-password" required />
		</label>
		<p v-if="error" class="alert alert-error">{{ error }}</p>
		<button class="btn btn-primary btn-block" :disabled="loading">{{ loading ? 'Connexion…' : 'Se connecter' }}</button>
		<RouterLink :to="{ name: 'forgot' }" class="small link">Mot de passe oublié ?</RouterLink>
	</form>
	</AuthLayout>
</template>
