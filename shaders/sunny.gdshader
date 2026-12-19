shader_type canvas_item;
// The background photo, warmer and more colourful, with golden light from the upper left.

uniform float saturation = 1.22;
uniform vec3 warm = vec3(1.06, 1.0, 0.9);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float luma = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(vec3(luma), c.rgb, saturation) * warm;
	float sun = smoothstep(0.9, 0.0, distance(UV, vec2(0.0, 0.0)));
	c.rgb += vec3(1.0, 0.82, 0.45) * sun * 0.16;
	COLOR = vec4(clamp(c.rgb, 0.0, 1.0), c.a) * COLOR;
}
