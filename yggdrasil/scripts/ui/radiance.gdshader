shader_type canvas_item;
render_mode unshaded, blend_add;

// UV.x runs from -1 to length/radius + 1. A point is a zero-length beam.
varying float span;
void vertex() {
	span = COLOR.a * 64.0;
}
void fragment() {
	vec2 d = vec2(UV.x-clamp(UV.x,0.,span), UV.y);
	float r2 = dot(d,d);
	float edge = max(0.,1.-r2);
	COLOR = vec4(COLOR.rgb * edge*edge / (1.+6.*r2),1.);
}
