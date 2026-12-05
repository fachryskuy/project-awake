shader_type canvas_item;

uniform vec4 background_key : source_color = vec4(0.035294, 0.039216, 0.078431, 1.0);
uniform float key_tolerance = 0.025;
uniform float edge_softness = 0.02;

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float key_distance = distance(texel.rgb, background_key.rgb);
	COLOR.a *= smoothstep(key_tolerance, key_tolerance + edge_softness, key_distance);
}
