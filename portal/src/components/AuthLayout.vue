<script setup>
import { config } from '../lib/session.js';
import BrandMark from './BrandMark.vue';
import DotsBackground from './DotsBackground.vue';
</script>

<template>
	<div class="auth">
		<section class="auth-side">
			<BrandMark large />
			<div class="auth-form">
				<slot />
			</div>
		</section>
		<aside class="auth-art" :style="config.background ? { backgroundImage: `url(${config.background})` } : {}">
			<DotsBackground v-if="!config.background" :color="config.color" />
			<img v-if="config.foreground" :src="config.foreground" alt="" class="auth-foreground" />
			<p v-if="config.note" class="auth-note">{{ config.note }}</p>
		</aside>
	</div>
</template>
