shader_type spatial;
// Painted-metal table-hockey figure. Red paint is swapped to the team colour.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform vec3 team : source_color = vec3(0.8, 0.1, 0.1);
uniform float swap = 0.0;
uniform float gloss = 0.8;
uniform float metal = 0.3;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	if (swap > 0.5) {
		vec3 hsv = rgb2hsv(col);
		float d = min(hsv.x, 1.0 - hsv.x);
		float red = smoothstep(0.055, 0.03, d) * smoothstep(0.4, 0.55, hsv.y);
		vec3 th = rgb2hsv(team);
		vec3 n = vec3(th.x, clamp(hsv.y * th.y / 0.85, 0.0, 1.0), clamp(hsv.z * th.z / 0.75, 0.0, 1.0));
		col = mix(col, hsv2rgb(n), red);
	}
	ALBEDO = col;
	vec3 orm = texture(orm_tex, UV).rgb;
	ROUGHNESS = mix(orm.g, 0.12, gloss);
	METALLIC = metal;
	SPECULAR = 0.7;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
}
