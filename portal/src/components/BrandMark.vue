<script setup>
import { config } from '../lib/session.js';

defineProps({ large: Boolean });
</script>

<template>
	<RouterLink to="/" class="brand" :class="{ large }">
		<span class="brand-logo">
			<img v-if="config.logo" :src="config.logo" alt="" />
			<span v-else>{{ config.title.charAt(0) }}</span>
		</span>
		<span class="brand-text">
			<strong>{{ config.title }}</strong>
			<small v-if="config.descriptor">{{ config.descriptor }}</small>
		</span>
	</RouterLink>
</template>
