shader_type canvas_item;
render_mode unshaded;

// Grade only the original painted clearing. No screen copy or UI in this pass.
uniform vec4 shade : source_color;
uniform vec4 light_ink : source_color;
#include "res://scripts/ui/meadow_motion.gdshaderinc"
uniform bool moving;
uniform bool responding;
uniform sampler2D light_field : filter_linear,repeat_disable;
uniform vec4 to_field;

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
// Five channels traced in the painted glade, in normalized texture space.
vec3 fall(vec2 uv, vec2 a, vec2 b, float width) {
	float t = (uv.y-a.y)/(b.y-a.y);
	float x = (uv.x-mix(a.x,b.x,t))/width;
	float mask = (1.-smoothstep(.46,1.,abs(x)))*smoothstep(-.09,.12,t)*(1.-smoothstep(.88,1.07,t));
	float v = clock*2.5+.34*sin(x*3.+clock*1.3)-t*3.8;
	float streak = sin(17.*x+1.7*sin(v*2.))*.5+.5;
	return vec3(mask,mask*streak*pow(.5+.5*cos(v*4.+x*6.),3.),0.);
}
float pool(vec2 uv,vec2 center,float radius,float push) {
	vec2 d = (uv-center)/radius;
	d.y *= 2.9;
	float r = length(d);
	return (1.-smoothstep(.3,1.,r))*sin(r*21.-clock*5.7+push*3.+sin(d.x*7.+clock));
}

uniform sampler2D clearing : source_color,filter_linear_mipmap,repeat_disable;
vec3 living_glade(vec2 uv) {
	vec2 p = ground_origin+uv*ground_size;
	vec3 hit = wake(p);
	vec3 state = climate_on ? texture(climate,uv).rgb : vec3(0.);
	float ice = smoothstep(.08,.86,state.g);
	float water = 0.;
	float gust = breeze(p);
	float side = min(uv.x,1.-uv.x);
	float crown = (1.-smoothstep(.05,.18,side))*(1.-smoothstep(.12,.42,uv.y));
	float fringe = (1.-smoothstep(.025,.12,side));
	vec3 magic = vec3(0.);
	if(responding) {
		magic = texture(light_field,p*to_field.xy+to_field.zw).rgb;
	}
	float spark = max(magic.r,max(magic.g,magic.b));
	vec2 shift = vec2(0.);
	vec3 shine = vec3(0.);
	if(side<.16) {
		vec3 stream;
		float ring;
		if(uv.x<.5) {
			stream = fall(uv,vec2(.070,.475),vec2(.079,.597),.012)
				+fall(uv,vec2(.058,.642),vec2(.050,.741),.011)
				+fall(uv,vec2(.069,.753),vec2(.071,.932),.014);
			ring = pool(uv,vec2(.078,.594),.032,hit.z)+pool(uv,vec2(.064,.934),.058,hit.z);
		} else {
			stream = fall(uv,vec2(.947,.57),vec2(.940,.724),.011)
				+fall(uv,vec2(.921,.763),vec2(.919,.928),.013);
			ring = pool(uv,vec2(.935,.726),.03,hit.z)+pool(uv,vec2(.926,.929),.056,hit.z);
		}
		vec2 basin = uv.x<.5 ? vec2(.064,.934) : vec2(.926,.929);
		float pond = 1.-smoothstep(.029,.063,length((uv-basin)*vec2(1.,.72)));
		water = max(pond,stream.x);
		float ripple = ring*(1.+hit.z*1.8+spark);
		shift.y += .004*ring+.006*stream.y;
		shift.x += stream.x*(.0009*sin(uv.y*75.-clock*4.)-.0012*gust);
		shine += vec3(.49,.96,1.)*(.54*stream.y+.16*max(0.,ripple));
		shine += magic*(stream.x+abs(ring))*.49;
	}
	shift *= 1.-ice;
	shine *= 1.-ice;
	float leaf = crown*.8+fringe*.16;
	shift.x -= leaf*(.004*gust+.0007*sin(clock*2.7+uv.y*53.));
	shift.y += leaf*.0018*sin(clock*2.+uv.x*51.);
	shift -= hit.xy*.048/ground_size;
	vec3 ink = texture(clearing,uv+shift).rgb;
	float moss = cloud(p*vec2(.8,1.44)+cloud(p*3.));
	float sweep = smoothstep(.53,1.1,gust+cloud(p*2.)*.27);
	ink *= 1.+(moss-.5)*.43+.065*sweep;
	ink += vec3(.065,.046,-.026)*smoothstep(.32,.83,moss)*(1.-fringe);
	if (state.r+state.g>.001) {
		float grain = cloud(p*18.)*.67+cloud(p*39.)*.33;
		float soot = smoothstep(.04,.88,state.r+(grain-.5)*state.r*.55);
		vec3 ash = mix(vec3(.074,.052,.06),vec3(.32,.21,.14),grain*grain);
		float embers = smoothstep(.49,.75,grain+.09*sin(clock*6.+p.x*19.));
		ink = mix(ink,ash+vec3(.27,.075,.012)*(1.-soot),soot*(1.-water));
		shine += vec3(1.,.27,.028)*state.b*embers*1.64*(1.-water);
		float snow = smoothstep(.04,.96,state.g+(grain-.5)*state.g*.6);
		vec3 rime = mix(vec3(.20,.42,.53),vec3(.56,.73,.79),grain);
		float bank = 1.-smoothstep(.055,.157,side);
		float relief = smoothstep(.03,.45,dot(ink,vec3(.25,.6,.15)));
		ink = mix(ink,rime*(.48+.54*relief)+ink*.38,snow*(.71-.29*bank));
		if(water*ice>.001) {
			// Stationary ice facets replace the moving specular streaks.
			float facet = cloud(p*vec2(7.,2.8)+grain*.31);
			float seam = 1.-smoothstep(.006,.039,abs(facet-.53));
			vec3 glaze = mix(vec3(.17,.42,.60),vec3(.57,.82,.95),facet)+seam*.21;
			ink = mix(ink,glaze,water*ice*.91);
		}
	}
	return ink+shine+vec3(.09,.13,.06)*hit.z;
}

void fragment() {
	vec3 ink = moving ? living_glade(UV) : texture(TEXTURE,UV).rgb;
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
