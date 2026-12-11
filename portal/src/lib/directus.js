import { createDirectus, authentication, rest } from '@directus/sdk';

// The portal is served by Directus itself, so the API is on the same origin.
// Session mode: Directus keeps the session in an httpOnly cookie, nothing in localStorage.
export const directus = createDirectus(window.location.origin)
	.with(authentication('session', { credentials: 'include', autoRefresh: true }))
	.with(rest({ credentials: 'include' }));

export function errorMessage(err) {
	const first = err?.errors?.[0];
	if (first?.extensions?.code === 'INVALID_CREDENTIALS') return 'Email ou mot de passe incorrect.';
	if (first?.extensions?.code === 'FORBIDDEN') return "Vous n'avez pas les droits pour cette action.";
	if (first?.extensions?.code === 'CURRENT_PASSWORD_REQUIRED') return 'Saisissez votre mot de passe actuel pour changer l’email ou le mot de passe.';
	if (first?.extensions?.code === 'INVALID_CURRENT_PASSWORD') return 'Mot de passe actuel incorrect.';
	if (first?.extensions?.code === 'REQUESTS_EXCEEDED') return 'Trop de tentatives, réessayez dans un moment.';
	return first?.message || err?.message || 'Une erreur est survenue.';
}
