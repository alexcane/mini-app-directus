import { createApp } from 'vue';
import App from './App.vue';
import { router } from './router.js';
import { loadConfig } from './lib/session.js';
import './style.css';

loadConfig().finally(() => {
	createApp(App).use(router).mount('#app');
});
