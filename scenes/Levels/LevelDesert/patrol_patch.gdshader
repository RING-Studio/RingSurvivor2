shader_type canvas_item;
render_mode unshaded;

uniform sampler2D grain : source_color, repeat_enable, filter_linear;
uniform float radius;
uniform float phase;
uniform bool poison;
varying vec2 local;
varying vec2 world;

void vertex() {
	local = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec2 seed2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	p3 += dot(p3,p3.yzx+33.33);
	return fract((p3.xx+p3.yz)*p3.zy);
}

// 每格一丛尖叶，长短和偏向由世界坐标决定。根部暗，叶尖向着风弯曲。
vec3 blades(vec2 p, vec3 base, float wind, float density) {
	vec2 id = floor(p);
	vec2 r = seed2(id);
	vec2 uv = fract(p) - vec2(0.5 + (r.x - 0.5)*0.21, 0.94);
	float h = -uv.y;
	float tip = 0.46 + r.y*0.46;
	float s = h/tip;
	float x = uv.x - h*(wind + (r.x-.5)*.48);
	float stems = min(abs(x), min(abs(x-.48*h),abs(x+.48*h)));
	float leaf = 1.0-smoothstep(0.0, 0.115, stems+.095*s);
	leaf *= smoothstep(.015,.12,h)*(1.0-smoothstep(.75,1.0,s));
	leaf *= smoothstep(.16,.57,r.y + density);
	vec3 tint = mix(vec3(.105,.23,.15),vec3(.68,.735,.30),s);
	tint = mix(tint,vec3(.84,.72,.31),step(.95,r.x)*.55);
	float shadow = (1.0-smoothstep(.0,.12,abs(uv.y))) * (1.0-smoothstep(.02,.4,abs(uv.x)));
	return mix(base*(1.0-.32*shadow), tint,leaf*.93);
}

void fragment() {
	float a = atan(local.y,local.x);
	float size = radius * (.83 + .09*sin(3.0*a+phase)+.05*cos(5.0*a-phase)+.03*sin(9.0*a));
	float d = length(local)-size;
	float grit = texture(grain,world/122.0).g - .64;
	float grainy = texture(grain,world/413.0).g - .64;
	float mottled = sin(world.x*.075+world.y*.042+sin(world.y*.14))*0.18
		+ cos(world.y*.081+sin(world.x*.064)*2.3)*.19 + grainy*1.8 + grit;
	float t = TIME;
	vec3 col;
	float alpha;
	if (!poison) {
		float wind = sin(world.x*.026+world.y*.018-t*1.4)*.13+.11;
		vec3 meadow = mix(vec3(.18,.34,.245), vec3(.53,.57,.255), smoothstep(-.37,.51,mottled));
		meadow += .50*grit + .35*grainy;
		float edge = smoothstep(-23.0,4.0,d + mottled*15.0);
		meadow = mix(meadow,vec3(.72,.60,.27)+grit,.58*edge);
		col = blades(world/vec2(5.5,6.0),meadow,wind,mottled);
		col = blades(world/vec2(8.2,9.0)+3.135,col,wind,mottled-.18);
		alpha = 1.0 - smoothstep(-10.0,10.0,d + 14.0*mottled);
	} else {
		// 从紫黑色污染源向黄绿色酸蚀边缘渐变，蒸汽泡和波圈只出现在池内。
		float eddy = sin(d*.118 + 6.0*mottled + t*.57);
		float mixin = smoothstep(-.3,.63,mottled+.15*eddy);
		col = mix(vec3(.235,.15,.26),vec3(.385,.495,.177),mixin);
		col += .34*grit + .40*grainy;
		col += vec3(.15,.25,.03)*smoothstep(.93,1.0,eddy)*.39;
		vec2 tile = world / 35.0;
		vec2 rv = seed2(floor(tile));
		vec2 bubble = fract(tile)-.5-(rv-.5)*.62;
		float age = fract(t*.39+rv.x);
		float bubble_d = length(bubble*vec2(1.0,1.35)) - age*.157;
		float rim = 1.0 - smoothstep(.0,.044,abs(bubble_d));
		col += vec3(.52,.68,.11) * rim * (1.0-age)*(1.0-smoothstep(-12.0,-5.0,d));
		float shore = d+4.0*mottled;
		float foam = 1.0 - smoothstep(1.0,4.8,abs(shore));
		col = mix(col,vec3(.70,.855,.24),foam*(.85+.13*sin(t*2.4)));
		alpha = 1.0 - smoothstep(.0,7.0,shore);
	}
	COLOR = vec4(col,alpha);
}
