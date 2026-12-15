shader_type canvas_item;
render_mode unshaded;

// Grade only the original painted clearing. No screen copy or UI in this pass.
uniform vec4 shade : source_color;
uniform vec4 light_ink : source_color;
uniform float clock;
uniform float strength;
uniform float shafts;
uniform float cloud_depth;

float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float cloud(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),
		mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}
void fragment() {
	vec3 ink = texture(TEXTURE,UV).rgb;
	float luma = dot(ink,vec3(.24,.62,.14));
	vec2 uv = UV * vec2(4.8,3.3) + clock*vec2(.047,.017);
	float canopy = cloud(uv)*.7 + cloud(uv*2.43-clock*.065)*.3;
	float beam = UV.x+UV.y*.21 + .013*sin(clock*.23);
	float sun = pow(cloud(vec2(beam*28.,clock*.06)),3.) * (1.-UV.y);
	float rim = smoothstep(.26,.70,length(UV-vec2(.5,.48)));
	vec3 pigment = mix(shade.rgb,light_ink.rgb,smoothstep(.04,.77,luma));
	vec3 scene = pigment * (.46 + 1.02*luma) + (ink-vec3(luma))*.32;
	scene *= 1.0+cloud_depth*(canopy-.55)-rim*.22;
	scene += light_ink.rgb * (shafts*sun + .08*canopy*rim);
	COLOR = vec4(mix(ink*vec3(.94,.99,.96),scene,strength),1.);
}
