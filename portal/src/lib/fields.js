// Turns Directus field definitions into something a generic form can render.

const AUTO_SPECIALS = ['uuid', 'user-created', 'user-updated', 'role-created', 'role-updated', 'date-created', 'date-updated'];
const TEXTAREA_INTERFACES = ['input-multiline', 'input-rich-text-html', 'input-rich-text-md', 'input-code'];
const MULTI_INTERFACES = ['select-multiple-checkbox', 'select-multiple-dropdown', 'select-multiple-checkbox-tree'];

export function titleCase(key) {
	return key
		.replace(/[_-]+/g, ' ')
		.replace(/\s+/g, ' ')
		.trim()
		.replace(/^./, (c) => c.toUpperCase());
}

function translated(translations, fallback) {
	if (!Array.isArray(translations) || translations.length === 0) return fallback;
	const fr = translations.find((t) => t.language?.toLowerCase().startsWith('fr'));
	return (fr || translations[0]).translation || fallback;
}

export function collectionLabel(collection) {
	return translated(collection.meta?.translations, titleCase(collection.collection));
}

export function fieldLabel(field) {
	return translated(field.meta?.translations, titleCase(field.field));
}

export function fieldKind(field) {
	const iface = field.meta?.interface;
	const special = field.meta?.special || [];
	const choices = field.meta?.options?.choices;

	if (iface === 'presentation-divider') return 'divider';
	if (iface === 'presentation-notice') return 'notice';
	if (field.type === 'alias') return null; // o2m, m2m, groups...: not supported in V1
	if (special.includes('m2o') || special.includes('m2a')) return null;
	if (iface === 'file' || iface === 'file-image' || special.includes('file')) return 'file';
	if (field.type === 'boolean') return 'boolean';
	if (MULTI_INTERFACES.includes(iface) && choices?.length) return 'multi';
	if (iface === 'select-radio' && choices?.length) return 'radio';
	if (choices?.length) return 'select';
	if (iface === 'tags') return 'tags';
	if (TEXTAREA_INTERFACES.includes(iface) || field.type === 'text') return 'textarea';
	if (field.type === 'date') return 'date';
	if (field.type === 'dateTime' || field.type === 'timestamp') return 'datetime';
	if (field.type === 'time') return 'time';
	if (['integer', 'bigInteger'].includes(field.type)) return 'integer';
	if (['float', 'decimal'].includes(field.type)) return 'decimal';
	if (field.type === 'json') return null;
	return /e-?mail/i.test(field.field) ? 'email' : 'text';
}

/** Fields a user fills in when creating an item, in display order. */
export function inputFields(fields, allowed = ['*']) {
	const all = allowed.includes('*');
	return fields
		.filter((f) => {
			const meta = f.meta || {};
			if (meta.hidden || meta.readonly) return false;
			if ((meta.special || []).some((s) => AUTO_SPECIALS.includes(s))) return false;
			if (f.schema?.is_primary_key && (f.schema.has_auto_increment || f.type === 'uuid')) return false;
			if (f.type !== 'alias' && !all && !allowed.includes(f.field)) return false;
			return fieldKind(f) !== null;
		})
		.sort((a, b) => (a.meta?.sort ?? 999) - (b.meta?.sort ?? 999) || (a.meta?.id ?? 0) - (b.meta?.id ?? 0))
		.map((f) => ({
			key: f.field,
			kind: fieldKind(f),
			label: fieldLabel(f),
			note: f.meta?.note || '',
			required: Boolean(f.meta?.required),
			half: f.meta?.width === 'half',
			placeholder: f.meta?.options?.placeholder || '',
			choices: f.meta?.options?.choices || [],
			maxLength: f.schema?.max_length || null,
			defaultValue: f.schema?.default_value ?? null,
			title: f.meta?.options?.title || '',
			text: f.meta?.options?.text || '',
		}));
}

export function initialValue(field) {
	if (field.kind === 'boolean') return field.defaultValue === true || field.defaultValue === 1 || field.defaultValue === '1';
	if (field.kind === 'multi' || field.kind === 'tags') return [];
	if (field.kind === 'file') return null;
	return field.defaultValue ?? '';
}

/** Form value for an existing item (edit mode). */
export function itemValue(field, raw) {
	if (raw === null || raw === undefined) return initialValue({ ...field, defaultValue: null });
	if (field.kind === 'boolean') return Boolean(raw);
	if (field.kind === 'multi' || field.kind === 'tags') return Array.isArray(raw) ? [...raw] : [];
	if (field.kind === 'datetime') {
		// datetime-local wants local YYYY-MM-DDTHH:mm; timestamps come back in UTC.
		const s = String(raw);
		if (!/(Z|[+-]\d\d:?\d\d)$/.test(s)) return s.slice(0, 16);
		const d = new Date(s);
		return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
	}
	if (field.kind === 'date') return String(raw).slice(0, 10);
	return raw;
}

/** Value to send to Directus, or undefined to leave the field out. */
export function toPayload(field, value) {
	if (field.kind === 'divider' || field.kind === 'notice') return undefined;
	if (field.kind === 'boolean') return Boolean(value);
	if (field.kind === 'multi' || field.kind === 'tags') return value?.length ? value : undefined;
	if (value === '' || value === null || value === undefined) return undefined;
	if (field.kind === 'integer') return parseInt(value, 10);
	if (field.kind === 'decimal') return Number(value);
	return value;
}

export function displayValue(value) {
	if (value === null || value === undefined || value === '') return '—';
	if (typeof value === 'boolean') return value ? 'Oui' : 'Non';
	if (Array.isArray(value)) return value.join(', ');
	if (typeof value === 'object') return JSON.stringify(value);
	const s = String(value);
	if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(s)) return new Date(s).toLocaleString('fr-FR');
	return s;
}
