// Applies the project's appearance settings to the portal: color, favicon, light/dark mode and
// the theme overrides set in Settings > Appearance (the tokens the portal also uses).

const root = document.documentElement;

function setVar(name, value) {
	if (value) root.style.setProperty(name, value);
}

function applyOverrides(overrides, prefix) {
	if (!overrides || typeof overrides !== 'object') return;
	setVar(`--${prefix}primary`, overrides.primary);
	setVar(`--${prefix}bg`, overrides.backgroundSubdued || overrides.background);
	setVar(`--${prefix}surface`, overrides.background);
	setVar(`--${prefix}text`, overrides.foreground);
	setVar(`--${prefix}muted`, overrides.foregroundSubdued);
	setVar(`--${prefix}border`, overrides.borderColor || overrides.borderColorSubdued);
	setVar(`--${prefix}radius`, overrides.borderRadius);
}

export function applyBranding(project, title) {
	document.title = title;
	setVar('--brand', project.project_color);
	applyOverrides(project.theme_light_overrides, 'light-');
	applyOverrides(project.theme_dark_overrides, 'dark-');

	if (project.public_favicon) {
		let link = document.querySelector('link[rel="icon"]');
		if (!link) {
			link = document.createElement('link');
			link.rel = 'icon';
			document.head.appendChild(link);
		}
		link.href = `/assets/${project.public_favicon}`;
	}

	const appearance = project.default_appearance || 'auto';
	const media = window.matchMedia('(prefers-color-scheme: dark)');
	const update = () => (root.dataset.theme = appearance === 'auto' ? (media.matches ? 'dark' : 'light') : appearance);
	update();
	if (appearance === 'auto') media.addEventListener('change', update);
}
