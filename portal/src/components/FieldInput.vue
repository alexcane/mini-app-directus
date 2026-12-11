<script setup>
import { computed, ref } from 'vue';

const props = defineProps({
	field: { type: Object, required: true },
	modelValue: { default: null },
	error: { type: String, default: '' },
});
const emit = defineEmits(['update:modelValue']);

const value = computed({
	get: () => props.modelValue,
	set: (v) => emit('update:modelValue', v),
});

const inputType = computed(
	() =>
		({
			email: 'email',
			integer: 'number',
			decimal: 'number',
			date: 'date',
			datetime: 'datetime-local',
			time: 'time',
		})[props.field.kind] || 'text',
);

const tagDraft = ref('');
function addTag() {
	const tag = tagDraft.value.trim().replace(/,$/, '');
	if (tag && !value.value.includes(tag)) value.value = [...value.value, tag];
	tagDraft.value = '';
}
function removeTag(tag) {
	value.value = value.value.filter((t) => t !== tag);
}

function toggle(choice, checked) {
	value.value = checked ? [...value.value, choice] : value.value.filter((v) => v !== choice);
}

function onFile(event) {
	const file = event.target.files?.[0];
	if (file) value.value = file;
}
</script>

<template>
	<div class="field" :class="{ 'has-error': error }">
		<label v-if="field.kind === 'boolean'" class="check">
			<input v-model="value" type="checkbox" />
			<span>{{ field.label }}<em v-if="field.required">*</em></span>
		</label>
		<template v-else>
			<span class="label">{{ field.label }}<em v-if="field.required">*</em></span>

			<textarea v-if="field.kind === 'textarea'" v-model="value" rows="5" :placeholder="field.placeholder" :required="field.required" />

			<select v-else-if="field.kind === 'select'" v-model="value" :required="field.required">
				<option value="" disabled>Choisir…</option>
				<option v-for="c in field.choices" :key="c.value" :value="c.value">{{ c.text }}</option>
			</select>

			<div v-else-if="field.kind === 'radio'" class="choices">
				<label v-for="c in field.choices" :key="c.value" class="check">
					<input v-model="value" type="radio" :value="c.value" :name="field.key" />
					<span>{{ c.text }}</span>
				</label>
			</div>

			<div v-else-if="field.kind === 'multi'" class="choices">
				<label v-for="c in field.choices" :key="c.value" class="check">
					<input type="checkbox" :checked="value.includes(c.value)" @change="toggle(c.value, $event.target.checked)" />
					<span>{{ c.text }}</span>
				</label>
			</div>

			<div v-else-if="field.kind === 'tags'" class="tags">
				<span v-for="tag in value" :key="tag" class="tag">
					{{ tag }} <button type="button" aria-label="Retirer" @click="removeTag(tag)">×</button>
				</span>
				<input v-model="tagDraft" type="text" placeholder="Ajouter puis Entrée" @keydown.enter.prevent="addTag" @blur="addTag" />
			</div>

			<template v-else-if="field.kind === 'file'">
				<input type="file" :required="field.required && !value" @change="onFile" />
				<span v-if="value && typeof value === 'string'" class="file-current muted">
					Un fichier est déjà joint. <button type="button" class="link-btn" @click="value = null">Retirer</button>
				</span>
			</template>

			<input
				v-else
				v-model="value"
				:type="inputType"
				:step="field.kind === 'decimal' ? 'any' : field.kind === 'integer' ? '1' : undefined"
				:maxlength="field.maxLength || undefined"
				:placeholder="field.placeholder"
				:required="field.required"
			/>
		</template>
		<small v-if="error" class="error">{{ error }}</small>
		<small v-else-if="field.note" class="muted">{{ field.note }}</small>
	</div>
</template>
