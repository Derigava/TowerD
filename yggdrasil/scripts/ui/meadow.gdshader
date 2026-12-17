shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/ui/meadow_motion.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.);
uniform sampler2D light_field : filter_linear,repeat_disable;
uniform vec4 to_field;
uniform bool responding;
void vertex() {
	// Each blade keeps its root. The upper boughs of a fir share the trunk's bend.
	vec2 p = VERTEX;
	float weight = UV.x;
	vec3 state = vec3(0.);
	if(climate_on && weight>0.) {
		state = textureLod(climate,(p-ground_origin)/ground_size,0.).rgb;
	}
	if (weight>0.) {
		float charred = UV.y>0. ? state.r : 0.;
		float frost = state.g;
		weight *= (1.-charred)*(1.-.88*frost);
		VERTEX.y += UV.y*charred*.91;
		COLOR.rgb = mix(COLOR.rgb,vec3(.16,.073,.039),charred);
		COLOR.rgb = mix(COLOR.rgb,vec3(.78,.94,1.),frost*(UV.y>0. ? .94 : .38));
		COLOR.a *= 1.-charred*.69;
		vec3 wave = wake(p);
		float flow = breeze(p);
		vec3 magic = vec3(0.);
		if(responding) {
			magic = textureLod(light_field,p*to_field.xy+to_field.zw,0.).rgb;
		}
		float spark = max(magic.r,max(magic.g,magic.b));
		float tremor = sin(p.x*16.+clock*14.+p.y*8.)*spark;
		VERTEX.x += weight*(flow+.52*tremor+wave.x*2.2);
		VERTEX.y += weight*(.14*flow+wave.y*1.45+.38*wave.z);
		COLOR.rgb *= 1.+.16*flow+.24*wave.z;
		COLOR.rgb += magic*weight*2.4;
	}
	COLOR.rgb *= tint.rgb;
}
