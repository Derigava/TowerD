shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D radiance : repeat_disable, filter_linear;
uniform vec2 world_origin;
uniform vec2 world_size;
uniform float clock;
uniform vec4 sun : source_color;
uniform float daylight;
uniform vec4 ripples[6];
uniform int count;

float hash(vec2 p) {
	vec3 q = fract(p.xyx*vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float mist(vec2 p) {
	vec2 i = floor(p), f = smoothstep(vec2(0),vec2(1),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void fragment() {
	vec2 p = world_origin+UV*world_size;
	vec3 light = texture(radiance,UV).rgb;
	// Soft knee keeps stacked sources from bleaching the painted road.
	float peak = max(light.r,max(light.g,light.b));
	light /= 1.+.75*max(0.,peak-.48);
	float heat = max(0.,light.r-light.b*1.3);
	vec2 warp = vec2(sin(29.*p.y+clock*13.),cos(24.*p.x-clock*11.));
	vec2 st = SCREEN_UV+warp*SCREEN_PIXEL_SIZE*heat*1.9;
	float wave = 0.;
	for(int i=0; i<count; i++) {
		vec4 event = ripples[i];
		vec2 d = (UV-event.xy)*world_size/world_size.y;
		float r = length(d)/event.z;
		if (r<1.) {
			if (event.w<0.) {
				float bend = (1.-r)*(1.-r)*sin(clock*1.1-r*5.);
				st += vec2(-d.y,d.x)*.21*bend*world_size.y/world_size;
			} else {
				float front = (1.-smoothstep(.0,.14,abs(r-sqrt(event.w))))*(1.-event.w);
				st -= d*world_size.y/world_size*front*.16;
				wave += front;
			}
		}
	}
	vec3 paint = textureLod(scene,st,0.).rgb;
	vec3 soft = textureLod(scene,SCREEN_UV,2.4).rgb;
	vec3 far_glow = textureLod(scene,SCREEN_UV,4.).rgb;

	vec2 drift = p*vec2(.39,.64)-clock*vec2(.075,.025);
	float fog = mist(drift)*.7+mist(drift*2.2+clock*.054)*.3;
	float x = p.x+.49*p.y+.08*sin(clock*.31);
	float canopy = mist(vec2(x*.76,clock*.049));
	float shafts = pow(canopy,3.)*(.42+.58*mist(vec2(x*4.3,clock*.09)));
	float depth = 1.-UV.y*.88;
	float rim = smoothstep(.30,.72,length(UV-.5));
	vec3 ambient = mix(vec3(.66,.81,.94),vec3(1.09,1.02,.90),canopy);
	vec3 lit = paint*mix(vec3(1.),ambient,daylight)*(1.-.21*rim+.19*(fog-.5));
	lit += sun.rgb*vec3(1.,.86,.56)*shafts*depth*daylight*(.34+.3*fog);
	lit += vec3(.46,.71,.79)*smoothstep(.46,.89,fog)*(.04+.09*rim);
	// Reflect on painted edges, with softer scattering into the adjacent ground.
	vec3 diffuse = (light/(1.+.24*light))*(.28+.7*paint+.46*max(vec3(0.),paint-soft));
	lit += vec3(1.,.66,.21)*wave*.21;
	// Drifting pollen catches sunlight and passing spells.
	vec2 air = p*1.65+clock*vec2(-.074,.12);
	vec2 cell = floor(air);
	float seed = hash(cell);
	vec2 center = .5+.31*sin(vec2(seed*53.,seed*91.)+clock*vec2(.42,.33));
	float dist = length(fract(air)-center);
	float dust = (1.-smoothstep(.004,.046,dist))+.19*(1.-smoothstep(.01,.15,dist));
	lit += dust*(light+vec3(1.,.86,.46)*(.16+shafts))*(.5+.5*sin(103.*seed+clock*1.72));
	lit += (diffuse + light*far_glow*.24) / (1. + .32*dot(light,vec3(.3,.6,.1)));
	lit += max(soft-.57,vec3(0.))*.29+max(far_glow-.43,vec3(0.))*.23;
	lit += (paint-soft)*.13;
	vec3 excess = max(lit-.78,vec3(0.));
	COLOR = vec4(min(lit,vec3(.78))+excess/(1.+4.55*excess),1.);
}
