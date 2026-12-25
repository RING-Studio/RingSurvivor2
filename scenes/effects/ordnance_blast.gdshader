shader_type canvas_item;
render_mode unshaded;

// This is one quad per detonation. Animation time comes from game delta
// so that a draft screen freezes the plume along with the shells.
uniform float age = 0.0;
uniform float variation = 0.0;
uniform vec4 accent : source_color = vec4(1.0, 0.57, 0.15, 1.0);

float hash21(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(.1471, .2963, .1169));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + 1.0), f.x), f.y);
}

void vertex() {
	// No texture is bound to this procedural quad.
	UV = VERTEX * .5 + .5;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	float t = age;
	float swell = 1.0 - exp(-11.0 * (t + 0.018));
	float flash = 1.0 - smoothstep(0.0, 0.29, t);
	float fade = 1.0 - smoothstep(0.26, 1.0, t);
	vec2 drift = vec2(0.15, -0.31) * t * t;
	vec2 q = (p - drift) / (.36 + .64 * swell);
	vec2 uv = q * 6.5 + vec2(variation, t * 1.95);
	float n = noise(uv);
	n = 0.55 * n + 0.29 * noise(uv * 2.1 + 1.8 * n) + 0.16 * noise(uv * 5.2);
	// Expanding shells of smoke with a hot turbulent rim and a cooling center.
	float d = length(q) + 0.63 * (n - 0.5);
	float smoke = (1.0 - smoothstep(0.33, 0.63, d)) * fade;
	float fire = 1.0 - smoothstep(0.06, 0.56, abs(d - swell * 0.21) + t * 0.97 - flash * 0.16);
	vec3 soot = mix(vec3(.12, .085, .076), vec3(.70, .53, .40), n * n + t * .6);
	vec3 heat = mix(vec3(.74, .125, .03), vec3(1.0, .58, .08), smoothstep(.04, .48, fire));
	heat = mix(heat, vec3(1.0, .99, .82), smoothstep(.44, .95, fire));
	vec3 col = mix(soot, heat, smoothstep(.0, .44, fire));
	float alpha = max(smoke * (.46 + flash * .44), smoothstep(.04, .40, fire) * .94);
	// Shock front stops at the true damage radius. Fine edge is visible at t=0.
	float wave = 1.0 - pow(max(0.0, 1.0 - t * 2.15), 3.0);
	float rim = abs(r - wave * .968);
	float dust = (1.0 - smoothstep(.02, .16, rim + .12 * (n - .5))) * fade;
	float edge = (1.0 - smoothstep(.0, .04, rim)) * (1.0 - smoothstep(.10, .55, t));
	float bound = smoothstep(.962, .989, r) * (1.0 - smoothstep(.0, .42, t));
	float light = max(edge, bound * .63);
	col = mix(col, vec3(1.0, .78, .49), dust * .5);
	col = mix(col, mix(accent.rgb, vec3(1.0), .31), min(1.0, light * 2.5));
	COLOR = vec4(col, max(alpha, max(light, dust * .29)));
}
