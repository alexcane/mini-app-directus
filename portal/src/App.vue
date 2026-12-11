<script setup>
import { ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { config, session, logout, displayName, avatarUrl } from './lib/session.js';
import BrandMark from './components/BrandMark.vue';
import UserIcon from './components/UserIcon.vue';

const router = useRouter();
// Falls back to a user icon when there is no avatar or the role can't read the file.
const avatarFailed = ref(false);
watch(() => session.user?.avatar, () => (avatarFailed.value = false));

async function onLogout() {
	await logout();
	router.push({ name: 'login' });
}
</script>

<template>
	<div v-if="session.user && !$route.meta.public" class="layout">
		<nav class="sidebar">
			<div class="sidebar-brand"><BrandMark /></div>
			<div class="nav">
				<RouterLink to="/" class="nav-link" exact-active-class="active">Accueil</RouterLink>
				<!-- Users with App Access only. -->
				<a v-if="session.user.studio" href="/admin/users" class="nav-link">Administration</a>
				<p class="nav-title">{{ config.groupLabel }}</p>
				<RouterLink
					v-for="entry in session.collections"
					:key="entry.collection"
					:to="{ name: entry.canRead ? 'items' : 'create', params: { collection: entry.collection } }"
					class="nav-link"
					:class="{ active: $route.params.collection === entry.collection }"
				>
					{{ entry.label }}
				</RouterLink>
				<p v-if="session.collectionsError" class="nav-empty error">{{ session.collectionsError }}</p>
				<p v-else-if="!session.collections.length" class="nav-empty">Rien de disponible pour le moment.</p>
			</div>
			<div class="sidebar-user">
				<RouterLink to="/profile" class="user-link" title="Mon profil">
					<span class="avatar">
						<img v-if="avatarUrl(session.user) && !avatarFailed" :src="avatarUrl(session.user)" alt="" @error="avatarFailed = true" />
						<UserIcon v-else />
					</span>
					<span class="user-name">{{ displayName(session.user) }}</span>
				</RouterLink>
				<button class="icon-btn" title="Déconnexion" aria-label="Déconnexion" @click="onLogout">
					<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
						<path fill="currentColor" d="M5 21q-.825 0-1.412-.587T3 19V5q0-.825.588-1.412T5 3h7v2H5v14h7v2zm11-4-1.375-1.45 2.55-2.55H9v-2h8.175l-2.55-2.55L16 7l5 5z" />
					</svg>
				</button>
			</div>
		</nav>
		<main class="content">
			<RouterView :key="$route.fullPath" />
		</main>
	</div>
	<RouterView v-else />
</template>
