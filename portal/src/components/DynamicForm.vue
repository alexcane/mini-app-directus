<script setup>
import { reactive, ref } from 'vue';
import { createItem, updateItem, uploadFiles } from '@directus/sdk';
import { directus, errorMessage } from '../lib/directus.js';
import { initialValue, itemValue, toPayload } from '../lib/fields.js';
import FieldInput from './FieldInput.vue';

const props = defineProps({
	collection: { type: String, required: true },
	fields: { type: Array, required: true },
	// Edit mode: the item to update and its primary key.
	item: { type: Object, default: null },
	itemId: { type: [String, Number], default: null },
});
const emit = defineEmits(['submitted']);

const editing = props.item !== null;
const start = (f) => (editing ? itemValue(f, props.item[f.key]) : initialValue(f));
const values = reactive(Object.fromEntries(props.fields.map((f) => [f.key, start(f)])));
const snapshot = JSON.stringify(values);
const initial = JSON.parse(snapshot);
const error = ref('');
const fieldErrors = reactive({});
const saving = ref(false);

async function uploadFile(file) {
	const data = new FormData();
	data.append('file', file);
	const uploaded = await directus.request(uploadFiles(data));
	return uploaded.id;
}

async function submit() {
	error.value = '';
	Object.keys(fieldErrors).forEach((k) => delete fieldErrors[k]);
	saving.value = true;
	try {
		const payload = {};
		for (const field of props.fields) {
			let value = values[field.key];
			// Edit mode only sends what changed (a picked File always counts as a change).
			if (editing && !(value instanceof File) && JSON.stringify(value) === JSON.stringify(initial[field.key])) continue;
			if (field.kind === 'file' && value instanceof File) value = await uploadFile(value);
			const out = toPayload(field, value);
			if (out !== undefined) payload[field.key] = out;
			else if (editing && field.kind !== 'divider' && field.kind !== 'notice') payload[field.key] = field.kind === 'multi' || field.kind === 'tags' ? [] : null;
		}
		if (editing) {
			if (Object.keys(payload).length) await directus.request(updateItem(props.collection, props.itemId, payload));
		} else {
			await directus.request(createItem(props.collection, payload));
		}
		emit('submitted');
	} catch (err) {
		// Directus validation errors name the field in extensions.field.
		for (const e of err?.errors || []) {
			if (e.extensions?.field) fieldErrors[e.extensions.field] = e.message;
		}
		error.value = errorMessage(err);
	} finally {
		saving.value = false;
	}
}
</script>

<template>
	<form class="card dyn-form" novalidate @submit.prevent="submit">
		<div class="grid">
			<template v-for="field in fields" :key="field.key">
				<h3 v-if="field.kind === 'divider'" class="span-2 divider">{{ field.title || field.label }}</h3>
				<p v-else-if="field.kind === 'notice'" class="span-2 alert alert-info">{{ field.text }}</p>
				<FieldInput v-else v-model="values[field.key]" :field="field" :error="fieldErrors[field.key]" :class="field.half ? 'span-1' : 'span-2'" />
			</template>
		</div>
		<p v-if="error" class="alert alert-error">{{ error }}</p>
		<div class="form-actions">
			<button class="btn btn-primary" :disabled="saving">{{ saving ? 'Envoi…' : editing ? 'Enregistrer' : 'Envoyer' }}</button>
			<slot name="actions" />
		</div>
	</form>
</template>
