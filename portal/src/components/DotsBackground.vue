<script setup>
// Animated dot grid on black, in the spirit of the Studio sign-in background (own WebGL shader).
// Dots are tinted with the project color; static on prefers-reduced-motion.
import { onBeforeUnmount, onMounted, ref } from 'vue';

const props = defineProps({ color: { type: String, default: null } });
const canvas = ref(null);
const fallback = ref(false);
let frame = 0;
let cleanup = () => {};

const VERT = `attribute vec2 p; void main() { gl_Position = vec4(p, 0.0, 1.0); }`;
const FRAG = `
precision highp float;
uniform vec2 res;
uniform float time;
uniform float dpr;
uniform vec3 tint;

void main() {
	float cell = 22.0 * dpr;
	vec2 uv = gl_FragCoord.xy / res.y;
	// Slow undulation of the surface the grid lies on.
	float wave = sin(uv.x * 1.7 + time * 0.22) * 0.05
		+ sin(uv.y * 2.3 - time * 0.17) * 0.04
		+ sin((uv.x + uv.y) * 1.2 + time * 0.11) * 0.035;
	vec2 pos = gl_FragCoord.xy + vec2(wave, wave * 0.8) * res.y;
	vec2 g = mod(pos, cell) - 0.5 * cell;
	float d = length(g);
	float radius = 1.1 * dpr;
	float dot = 1.0 - smoothstep(radius * 0.5, radius, d);
	// Bands of light drifting across the grid.
	float light = 0.5 + 0.5 * sin(uv.x * 3.1 + uv.y * 1.9 + time * 0.35 + wave * 12.0);
	float glow = 0.18 + 0.82 * light * light;
	gl_FragColor = vec4(tint * dot * glow, 1.0);
}`;

function hexToRgb(hex) {
	const m = /^#?([0-9a-f]{6})$/i.exec(hex || '');
	if (!m) return [1, 1, 1];
	const n = parseInt(m[1], 16);
	// Mostly white with a hint of the project color, like the Studio's light dots.
	return [(n >> 16) & 255, (n >> 8) & 255, n & 255].map((c) => 0.7 + 0.3 * (c / 255));
}

onMounted(() => {
	const el = canvas.value;
	const gl = el.getContext('webgl', { antialias: false, premultipliedAlpha: false });
	if (!gl) {
		fallback.value = true;
		return;
	}
	const shader = (type, src) => {
		const s = gl.createShader(type);
		gl.shaderSource(s, src);
		gl.compileShader(s);
		return s;
	};
	const prog = gl.createProgram();
	gl.attachShader(prog, shader(gl.VERTEX_SHADER, VERT));
	gl.attachShader(prog, shader(gl.FRAGMENT_SHADER, FRAG));
	gl.linkProgram(prog);
	if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
		fallback.value = true;
		return;
	}
	gl.useProgram(prog);
	const buf = gl.createBuffer();
	gl.bindBuffer(gl.ARRAY_BUFFER, buf);
	gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
	const loc = gl.getAttribLocation(prog, 'p');
	gl.enableVertexAttribArray(loc);
	gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);

	const u = (n) => gl.getUniformLocation(prog, n);
	const [uRes, uTime, uDpr, uTint] = ['res', 'time', 'dpr', 'tint'].map(u);
	gl.uniform3fv(uTint, hexToRgb(props.color));

	const resize = () => {
		const dpr = Math.min(window.devicePixelRatio || 1, 2);
		el.width = Math.round(el.clientWidth * dpr);
		el.height = Math.round(el.clientHeight * dpr);
		gl.viewport(0, 0, el.width, el.height);
		gl.uniform2f(uRes, el.width, el.height);
		gl.uniform1f(uDpr, dpr);
	};
	const observer = new ResizeObserver(resize);
	observer.observe(el);
	resize();

	const still = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
	const start = performance.now();
	const draw = (now) => {
		gl.uniform1f(uTime, (now - start) / 1000 + 20);
		gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
		if (!still) frame = requestAnimationFrame(draw);
	};
	frame = requestAnimationFrame(draw);

	cleanup = () => {
		cancelAnimationFrame(frame);
		observer.disconnect();
		gl.getExtension('WEBGL_lose_context')?.loseContext();
	};
});

onBeforeUnmount(() => cleanup());
</script>

<template>
	<canvas v-if="!fallback" ref="canvas" class="dots-bg" aria-hidden="true" />
	<div v-else class="dots-bg dots-static" aria-hidden="true" />
</template>

<style scoped>
.dots-bg { position: absolute; inset: 0; width: 100%; height: 100%; display: block; background: #000; }
.dots-static { background-image: radial-gradient(rgba(255, 255, 255, 0.35) 1px, transparent 1px); background-size: 22px 22px; }
</style>
