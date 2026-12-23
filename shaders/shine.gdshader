shader_type canvas_item;
// Makes fruit, vegetables and dishes look glossy without changing their art:
// a little more colour and contrast, a soft highlight on the upper left, and a
// bright band (the glint) that sweeps across when glint_pos moves from -0.4 to 1.8.

uniform float saturation = 1.18;
uniform float contrast = 1.07;
uniform float shine = 0.20;
uniform float glint_pos = -1.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float luma = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(vec3(luma), c.rgb, saturation);
	c.rgb = (c.rgb - 0.5) * contrast + 0.5;
	// warm highlight where the sun hits, upper left
	float d = distance(UV, vec2(0.36, 0.30));
	c.rgb += vec3(1.0, 0.96, 0.85) * shine * smoothstep(0.34, 0.0, d);
	// glint: a slanted band of light
	float band = UV.x + UV.y * 0.55;
	float g = smoothstep(0.08, 0.0, abs(band - glint_pos)) * 0.5;
	c.rgb += vec3(g);
	COLOR = vec4(clamp(c.rgb, 0.0, 1.0), c.a) * COLOR;
}
