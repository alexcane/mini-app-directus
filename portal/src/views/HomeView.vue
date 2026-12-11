<script setup>
import { session } from '../lib/session.js';
</script>

<template>
	<h1>Bonjour {{ session.user?.first_name || '' }}</h1>
	<div class="cards">
		<div v-for="entry in session.collections" :key="entry.collection" class="card entry-card">
			<h2>{{ entry.label }}</h2>
			<p v-if="entry.note" class="muted small">{{ entry.note }}</p>
			<div class="actions">
				<RouterLink v-if="entry.canCreate" :to="{ name: 'create', params: { collection: entry.collection } }" class="btn btn-primary">Nouveau</RouterLink>
				<RouterLink v-if="entry.canRead" :to="{ name: 'items', params: { collection: entry.collection } }" class="btn btn-ghost">Liste</RouterLink>
			</div>
		</div>
	</div>
	<p v-if="!session.collections.length" class="muted">Rien ne vous est ouvert pour le moment.</p>
</template>
