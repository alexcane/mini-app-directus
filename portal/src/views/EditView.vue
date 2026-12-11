<script setup>
import { computed, onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { customEndpoint, deleteItem, readItem } from '@directus/sdk';
import { directus, errorMessage } from '../lib/directus.js';
import { session } from '../lib/session.js';
import { inputFields } from '../lib/fields.js';
import DynamicForm from '../components/DynamicForm.vue';

const props = defineProps({
	collection: { type: String, required: true },
	id: { type: String, required: true },
});
const router = useRouter();

const entry = computed(() => session.collections.find((c) => c.collection === props.collection));
const fields = ref([]);
const item = ref(null);
const loading = ref(true);
const error = ref('');
const saved = ref(0);
const confirming = ref(false);
const deleting = ref(false);

const back = computed(() => ({ name: 'items', params: { collection: props.collection } }));

async function load() {
	const all = await directus.request(customEndpoint({ path: `/portal/api/collections/${props.collection}/fields`, method: 'GET' }));
	fields.value = inputFields(all, entry.value.updateFields);
	item.value = await directus.request(readItem(props.collection, props.id, { fields: ['*'] }));
}

onMounted(async () => {
	if (!entry.value?.canUpdate && !entry.value?.canDelete) {
		error.value = "Cette page n'existe pas ou ne vous est pas ouverte.";
		loading.value = false;
		return;
	}
	try {
		await load();
	} catch (err) {
		error.value = errorMessage(err);
	} finally {
		loading.value = false;
	}
});

async function onSaved() {
	await load();
	saved.value++;
}

async function remove() {
	deleting.value = true;
	error.value = '';
	try {
		await directus.request(deleteItem(props.collection, props.id));
		router.push(back.value);
	} catch (err) {
		error.value = errorMessage(err);
		confirming.value = false;
	} finally {
		deleting.value = false;
	}
}
</script>

<template>
	<p class="crumb"><RouterLink :to="back">← {{ entry?.label || 'Retour' }}</RouterLink></p>
	<h1>{{ entry?.canUpdate ? 'Modifier' : 'Détail' }}</h1>
	<p v-if="loading" class="muted">Chargement…</p>
	<p v-else-if="error && !item" class="alert alert-error">{{ error }}</p>
	<template v-else-if="item">
		<p v-if="saved" class="alert alert-success">Modifications enregistrées.</p>
		<p v-if="error" class="alert alert-error">{{ error }}</p>
		<DynamicForm
			v-if="entry.canUpdate"
			:key="saved"
			:collection="collection"
			:fields="fields"
			:item="item"
			:item-id="id"
			@submitted="onSaved"
		>
			<template #actions>
				<template v-if="entry.canDelete">
					<button v-if="!confirming" type="button" class="btn btn-danger-ghost" @click="confirming = true">Supprimer</button>
					<span v-else class="confirm">
						Supprimer définitivement ?
						<button type="button" class="btn btn-danger btn-sm" :disabled="deleting" @click="remove">{{ deleting ? 'Suppression…' : 'Oui, supprimer' }}</button>
						<button type="button" class="btn btn-ghost btn-sm" @click="confirming = false">Annuler</button>
					</span>
				</template>
			</template>
		</DynamicForm>
		<div v-else class="card form-actions">
			<button v-if="!confirming" type="button" class="btn btn-danger-ghost" @click="confirming = true">Supprimer</button>
			<span v-else class="confirm">
				Supprimer définitivement ?
				<button type="button" class="btn btn-danger btn-sm" :disabled="deleting" @click="remove">{{ deleting ? 'Suppression…' : 'Oui, supprimer' }}</button>
				<button type="button" class="btn btn-ghost btn-sm" @click="confirming = false">Annuler</button>
			</span>
		</div>
	</template>
</template>
