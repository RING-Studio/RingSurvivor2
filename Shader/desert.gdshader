shader_type canvas_item;
render_mode unshaded;

uniform sampler2D sand : source_color, repeat_enable, filter_linear;
uniform int surface : hint_enum("Sand", "Dune", "Road", "Sludge") = 0;
uniform float radius;
varying vec2 world;
varying vec2 local;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	local = VERTEX;
}

// 让沙纹沿世界坐标延续，第二层错开方向与周期，避免出现规则的重复砂砾。
vec3 ground(vec2 p) {
	vec3 base = texture(sand, p / 548.0).rgb;
	vec3 grain = texture(sand, vec2(-p.y, p.x) / 339.0).rgb;
	return mix(base, grain, 0.28);
}

void fragment() {
	vec3 base = ground(world);
	if (surface == 0) {
		COLOR *= vec4(base, 1.0);
	} else {
		float grit = texture(sand, world / 107.0).g - 0.64;
		float weather = clamp((base.g - 0.64) * 5.0 + grit * 4.0, -1.0, 1.0);
		float d = length(local) - radius;
		float alpha = 1.0;
		vec3 tint;
		if (surface == 2) {
			// 半掩在沙下的硬地，有磨损的中央虚线与两侧轮辙。
			float x = abs(local.x);
			d = x - radius;
			float shoulder = smoothstep(radius - 17.0, radius + 3.0, x + weather * 8.0);
			float rut = 1.0 - smoothstep(1.0, 6.5, abs(abs(x - radius * 0.43) - 7.0));
			vec3 asphalt = vec3(0.41, 0.365, 0.325) + (base.g - 0.64) * 0.8 + grit * 0.7;
			tint = mix(asphalt - rut * 0.055, base * 0.79, shoulder);
			float dash = step(22.0, mod(local.y, 48.0)) * (1.0 - smoothstep(0.95, 1.4, x));
			float stripe = 1.0 - smoothstep(0.48, 0.95, abs(x - radius + 12.0));
			tint = mix(tint, vec3(0.95, 0.80, 0.54), (dash + stripe) * clamp(0.6 + weather, 0.0, 0.85));
			alpha = 1.0 - smoothstep(-8.0, 6.0, d + 7.0 * weather);
		} else if (surface == 1) {
			// 沙脊的色差低于角色和弹道，接近边缘时逐渐露出底沙。
			float wave = world.y + 0.36 * world.x + 7.0 * sin(world.x * 0.037) + weather;
			float ridge = pow(0.5 + 0.5 * cos(wave * 0.30), 4.0);
			tint = base * vec3(1.01, 0.74, 0.55) + 0.10 * ridge + grit * 0.3;
			tint += vec3(0.16, 0.13, 0.06) * (1.0 - smoothstep(0.0, 11.0, abs(d + weather * 8.0)));
			alpha = 1.0 - smoothstep(-14.0, 11.0, d + 9.0 * weather);
		} else {
			float scum = smoothstep(0.18, 0.65, weather + sin(world.y * 0.1 + world.x * 0.07) * 0.13);
			tint = mix(vec3(0.19, 0.27, 0.16), vec3(0.36, 0.47, 0.19), scum) + grit * 0.65;
			float rim = 1.0 - smoothstep(0.8, 4.0, abs(d));
			tint = mix(tint, vec3(0.74, 0.91, 0.32), rim);
			alpha = 1.0 - smoothstep(0.0, 7.0, d);
		}
		COLOR = vec4(tint, alpha);
	}
}
