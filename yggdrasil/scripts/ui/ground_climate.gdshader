shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 origin;
uniform vec2 extent;
uniform vec4 marks[28];
uniform float heat[28];
uniform int count;
uniform float winter;

float hash(vec2 p) {
	vec3 v = fract(p.xyx*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void fragment() {
	vec2 p = origin+UV*extent;
	float n = noise(p*4.5)*.63+noise(p*12.)*.37;
	vec3 state = vec3(0.,smoothstep(.0,1.,winter+(n-.5)*winter*(1.-winter)*2.),0.);
	for (int i=0;i<count;i++) {
		vec4 m = marks[i];
		vec2 d = (p-m.xy)/m.z;
		float r2 = dot(d,d);
		if (r2>1.45) { continue; }
		float r = sqrt(r2)+(n-.5)*.46;
		float amount = abs(m.w)*(1.-smoothstep(.46,1.05,r));
		if(m.w<0.) {
			state.rb *= 1.-amount;
			state.g = max(state.g,amount);
		} else {
			state.g *= 1.-amount;
			state.r = max(state.r,amount);
			state.b = max(state.b,amount*heat[i]*smoothstep(.23,.7,r));
		}
	}
	COLOR = vec4(state,1.);
}
