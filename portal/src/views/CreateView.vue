<script setup>
import { computed, onMounted, ref } from 'vue';
import { customEndpoint } from '@directus/sdk';
import { directus, errorMessage } from '../lib/directus.js';
import { session } from '../lib/session.js';
import { inputFields } from '../lib/fields.js';
import DynamicForm from '../components/DynamicForm.vue';

const props = defineProps({ collection: { type: String, required: true } });

const entry = computed(() => session.collections.find((c) => c.collection === props.collection));
const fields = ref([]);
const loading = ref(true);
const error = ref('');
const sentCount = ref(0);

onMounted(async () => {
	if (!entry.value?.canCreate) {
		error.value = "Cette page n'existe pas ou ne vous est pas ouverte.";
		loading.value = false;
		return;
	}
	try {
		const all = await directus.request(customEndpoint({ path: `/portal/api/collections/${props.collection}/fields`, method: 'GET' }));
		fields.value = inputFields(all, entry.value.createFields);
	} catch (err) {
		error.value = errorMessage(err);
	} finally {
		loading.value = false;
	}
});
</script>

<template>
	<h1>{{ entry?.label || 'Nouveau' }}</h1>
	<p v-if="entry?.note" class="muted">{{ entry.note }}</p>
	<p v-if="loading" class="muted">Chargement…</p>
	<p v-else-if="error" class="alert alert-error">{{ error }}</p>
	<template v-else>
		<p v-if="sentCount" class="alert alert-success">
			C'est enregistré, merci.
			<RouterLink v-if="entry.canRead" :to="{ name: 'items', params: { collection } }">Voir la liste</RouterLink>
		</p>
		<DynamicForm :key="sentCount" :collection="collection" :fields="fields" @submitted="sentCount++" />
	</template>
</template>
