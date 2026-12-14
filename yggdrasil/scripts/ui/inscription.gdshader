shader_type canvas_item;
uniform float height = 24.0;
varying float y;
void vertex() {
	y = VERTEX.y/height;
}
void fragment() {
	float band = 1.0 - smoothstep(0.02,0.19,abs(y-0.39));
	float rim = 1.0-texture(TEXTURE,UV-vec2(0.0,TEXTURE_PIXEL_SIZE.y)).a;
	COLOR.rgb = mix(COLOR.rgb*vec3(1.0,0.95,0.83),vec3(1.0,0.97,0.81),0.58*band+0.31*rim);
}
