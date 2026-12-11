import{A as e,F as t,G as n,I as r,J as i,L as a,M as o,P as s,W as c,a as l,j as u,k as d,n as f,q as p,r as m,z as h}from"./index-BljUT8tn.js";var g={key:1,class:`dots-bg dots-static`,"aria-hidden":`true`},_=`attribute vec2 p; void main() { gl_Position = vec4(p, 0.0, 1.0); }`,v=`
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
}`,y=f({__name:`DotsBackground`,props:{color:{type:String,default:null}},setup(e){let n=e,i=c(null),s=c(!1),l=0,u=()=>{};function d(e){let t=/^#?([0-9a-f]{6})$/i.exec(e||``);if(!t)return[1,1,1];let n=parseInt(t[1],16);return[n>>16&255,n>>8&255,n&255].map(e=>.7+e/255*.3)}return r(()=>{let e=i.value,t=e.getContext(`webgl`,{antialias:!1,premultipliedAlpha:!1});if(!t){s.value=!0;return}let r=(e,n)=>{let r=t.createShader(e);return t.shaderSource(r,n),t.compileShader(r),r},a=t.createProgram();if(t.attachShader(a,r(t.VERTEX_SHADER,_)),t.attachShader(a,r(t.FRAGMENT_SHADER,v)),t.linkProgram(a),!t.getProgramParameter(a,t.LINK_STATUS)){s.value=!0;return}t.useProgram(a);let o=t.createBuffer();t.bindBuffer(t.ARRAY_BUFFER,o),t.bufferData(t.ARRAY_BUFFER,new Float32Array([-1,-1,1,-1,-1,1,1,1]),t.STATIC_DRAW);let c=t.getAttribLocation(a,`p`);t.enableVertexAttribArray(c),t.vertexAttribPointer(c,2,t.FLOAT,!1,0,0);let[f,p,m,h]=[`res`,`time`,`dpr`,`tint`].map(e=>t.getUniformLocation(a,e));t.uniform3fv(h,d(n.color));let g=()=>{let n=Math.min(window.devicePixelRatio||1,2);e.width=Math.round(e.clientWidth*n),e.height=Math.round(e.clientHeight*n),t.viewport(0,0,e.width,e.height),t.uniform2f(f,e.width,e.height),t.uniform1f(m,n)},y=new ResizeObserver(g);y.observe(e),g();let b=window.matchMedia(`(prefers-reduced-motion: reduce)`).matches,x=performance.now(),S=e=>{t.uniform1f(p,(e-x)/1e3+20),t.drawArrays(t.TRIANGLE_STRIP,0,4),b||(l=requestAnimationFrame(S))};l=requestAnimationFrame(S),u=()=>{cancelAnimationFrame(l),y.disconnect(),t.getExtension(`WEBGL_lose_context`)?.loseContext()}}),t(()=>u()),(e,t)=>s.value?(a(),o(`div`,g)):(a(),o(`canvas`,{key:0,ref_key:`canvas`,ref:i,class:`dots-bg`,"aria-hidden":`true`},null,512))}},[[`__scopeId`,`data-v-fd473571`]]),b={class:`auth`},x={class:`auth-side`},S={class:`auth-form`},C=[`src`],w={key:2,class:`auth-note`},T={__name:`AuthLayout`,setup(t){return(t,r)=>(a(),o(`div`,b,[d(`section`,x,[s(m,{large:``}),d(`div`,S,[h(t.$slots,`default`)])]),d(`aside`,{class:`auth-art`,style:p(n(l).background?{backgroundImage:`url(${n(l).background})`}:{})},[n(l).background?u(``,!0):(a(),e(y,{key:0,color:n(l).color},null,8,[`color`])),n(l).foreground?(a(),o(`img`,{key:1,src:n(l).foreground,alt:``,class:`auth-foreground`},null,8,C)):u(``,!0),n(l).note?(a(),o(`p`,w,i(n(l).note),1)):u(``,!0)],4)]))}};export{T as t};