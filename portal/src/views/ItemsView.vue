<script setup>
import { computed, onMounted, reactive, ref } from 'vue';
import { useRouter } from 'vue-router';
import { customEndpoint, readItems } from '@directus/sdk';
import { directus, errorMessage } from '../lib/directus.js';
import { session, displayName } from '../lib/session.js';
import UserIcon from '../components/UserIcon.vue';
import { inputFields, fieldLabel, displayValue } from '../lib/fields.js';

const props = defineProps({ collection: { type: String, required: true } });

const entry = computed(() => session.collections.find((c) => c.collection === props.collection));
const columns = ref([]);
const items = ref([]);
const pk = ref('id');
const users = reactive({});
const failedAvatars = reactive({});
const loading = ref(true);
const error = ref('');
const router = useRouter();

const editable = computed(() => entry.value?.canUpdate || entry.value?.canDelete);
function open(item) {
	if (editable.value && item[pk.value] != null) router.push({ name: 'edit', params: { collection: props.collection, id: String(item[pk.value]) } });
}

const USER_SPECIALS = ['user-created', 'user-updated'];
const api = (path) => directus.request(customEndpoint({ path: `/portal/api/collections/${props.collection}${path}`, method: 'GET' }));

function column(f) {
	const special = f.meta?.special || [];
	return { key: f.field, label: fieldLabel(f), user: special.some((s) => USER_SPECIALS.includes(s)) };
}

// Columns of the table layout set in the Studio (Settings > Presets & Bookmarks), in that order.
// Without a preset: date_created, then the first form fields.
function pickColumns(all, layoutFields) {
	const byKey = Object.fromEntries(all.map((f) => [f.field, f]));
	if (layoutFields?.length) {
		const keys = [...new Set(layoutFields.map((k) => k.split('.')[0]))].filter((k) => byKey[k] && byKey[k].type !== 'alias');
		if (keys.length) return keys.map((k) => column(byKey[k]));
	}
	const form = inputFields(all).filter((f) => !['divider', 'notice', 'file'].includes(f.kind)).slice(0, 6);
	return [...(byKey.date_created ? [byKey.date_created] : []), ...form.map((f) => byKey[f.key])].map(column);
}

function avatarSrc(id) {
	const u = users[id];
	return u?.avatar && !failedAvatars[id] ? `/portal/api/collections/${props.collection}/users/${id}/avatar?v=${u.avatar}` : null;
}

onMounted(async () => {
	if (!entry.value?.canRead) {
		error.value = "Cette page n'existe pas ou ne vous est pas ouverte.";
		loading.value = false;
		return;
	}
	try {
		const [all, layout] = await Promise.all([api('/fields'), api('/layout').catch(() => ({}))]);
		pk.value = all.find((f) => f.schema?.is_primary_key)?.field || 'id';
		columns.value = pickColumns(all, layout?.fields);
		const sort = layout?.sort?.length ? layout.sort : [all.some((f) => f.field === 'date_created') ? '-date_created' : `-${pk.value}`];
		// Which rows come back is decided by the role's read permission (e.g. user_created = $CURRENT_USER).
		items.value = await directus.request(readItems(props.collection, { fields: ['*'], sort, limit: 100 }));

		const ids = [...new Set(columns.value.filter((c) => c.user).flatMap((c) => items.value.map((i) => i[c.key])).filter(Boolean))];
		if (ids.length) {
			const found = await api(`/users?ids=${ids.join(',')}`).catch(() => []);
			found.forEach((u) => (users[u.id] = u));
		}
	} catch (err) {
		error.value = errorMessage(err);
	} finally {
		loading.value = false;
	}
});
</script>

<template>
	<div class="page-head">
		<h1>{{ entry?.label }}</h1>
		<RouterLink v-if="entry?.canCreate" :to="{ name: 'create', params: { collection } }" class="btn btn-primary btn-sm">Nouveau</RouterLink>
	</div>
	<p v-if="loading" class="muted">Chargement…</p>
	<p v-else-if="error" class="alert alert-error">{{ error }}</p>
	<p v-else-if="!items.length" class="muted">Rien pour le moment.</p>
	<div v-else class="table-wrap">
		<table :class="{ clickable: editable }">
			<thead>
				<tr>
					<th v-for="col in columns" :key="col.key">{{ col.label }}</th>
				</tr>
			</thead>
			<tbody>
				<tr v-for="(item, i) in items" :key="i" :tabindex="editable ? 0 : undefined" @click="open(item)" @keydown.enter="open(item)">
					<td v-for="col in columns" :key="col.key">
						<span v-if="col.user && item[col.key]" class="cell-user">
							<span v-if="avatarSrc(item[col.key])" class="avatar avatar-sm">
								<img :src="avatarSrc(item[col.key])" alt="" @error="failedAvatars[item[col.key]] = true" />
							</span>
							<UserIcon v-else class="user-icon-list" />
							{{ users[item[col.key]] ? displayName(users[item[col.key]]) : 'Utilisateur' }}
						</span>
						<template v-else>{{ displayValue(item[col.key]) }}</template>
					</td>
				</tr>
			</tbody>
		</table>
	</div>
</template>
