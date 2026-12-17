shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float clock;
uniform float atlas_extent;
uniform float side;
varying vec4 status;
varying float seed;
varying vec2 sheet_uv;

void vertex() {
	status = COLOR;
	seed = UV.x;
	sheet_uv = VERTEX/atlas_extent;
}
float hash(vec2 p) {
	vec3 q = fract(p.xyx*vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
float mask(sampler2D tex, vec2 uv, vec2 delta, vec2 local) {
	vec2 q = local+delta;
	if(any(lessThan(q,vec2(1.))) || any(greaterThan(q,vec2(111.)))) { return 0.; }
	return textureLod(tex,uv+delta/(112.*side),0.).a;
}
vec2 facets(vec2 p) {
	vec2 cell = floor(p);
	float first = 8., second = 8.;
	for(int y=-1;y<=1;y++) {
		for(int x=-1;x<=1;x++) {
			vec2 c = cell+vec2(float(x),float(y));
			vec2 v = c+vec2(hash(c),hash(c+19.))-p;
			float d = dot(v,v);
			second = min(second,max(first,d));
			first = min(first,d);
		}
	}
	return vec2(first,second-first);
}
void fragment() {
	vec2 px = fract(sheet_uv*side)*112.;
	vec2 p = (px-vec2(16.,26.))/vec2(80.,78.);
	float t = clock+seed*.373;
	vec4 raw = textureLod(TEXTURE,sheet_uv,0.);
	float a = smoothstep(.024,.96,raw.a);
	vec3 col = raw.rgb/max(raw.a,.01);
	float luma = dot(col,vec3(.24,.63,.13));
	float left = mask(TEXTURE,sheet_uv,vec2(-3.,0.),px);
	float right = mask(TEXTURE,sheet_uv,vec2(3.,0.),px);
	float below = mask(TEXTURE,sheet_uv,vec2(0.,4.),px);
	float above = mask(TEXTURE,sheet_uv,vec2(0.,-4.),px);
	float rim = smoothstep(.08,.94,max(max(left,right),max(above,below)));
	float edge = 1.-(left+right+above+below)*.25;
	vec3 extra = vec3(0.);
	float halo = 0.;
	if(status.r>.001 && max(a,rim)>.01) {
		vec2 crystal = facets(p*vec2(6.,5.)+seed);
		float crack = 1.-smoothstep(.01,.13,crystal.y);
		float glint = pow(max(0.,sin(8.*p.x+4.*p.y-clock*2.+seed)),12.);
		vec3 ice = mix(vec3(.055,.30,.54),vec3(.55,.93,1.),clamp(luma*1.23+crystal.x*.56,0.,1.));
		ice += vec3(.39,.61,.74)*(crack*.61+edge*.58+glint*.38);
		col = mix(col,ice,status.r*.82);
		halo = rim*status.r*.82;
		extra = vec3(.61,.91,1.)*halo;
	}
	if(status.b>.001) {
		float venom = noise(vec2(p.x*6.+seed,p.y*4.-t*.96));
		float pulse = smoothstep(.36,.76,venom+.09*sin(t*4.+seed));
		col = mix(col,vec3(.14,.47,.07)*(.21+luma*1.9)+vec3(.38,.46,.03)*pulse,status.b*.62);
		vec2 bubbles = p*vec2(5.,4.)+vec2(seed,t*1.38);
		float r = length(fract(bubbles)-.5);
		float size = .09+.1*hash(floor(bubbles));
		float bead = (1.-smoothstep(.015,.073,abs(r-size)))*smoothstep(.46,.86,hash(floor(bubbles)));
		float vein = 1.-smoothstep(.01,.078,abs(venom-.51));
		col += vec3(.43,.69,.1)*(bead+.24*vein)*status.b;
		float gas = rim*status.b*(.10+.46*pulse)*(1.-.6*status.g);
		extra += vec3(.53,.97,.08)*gas;
		halo += gas;
	}
	if(status.g>.001) {
		vec2 flow = vec2(p.x*6.+seed,p.y*3.+t*4.);
		float n = noise(flow)*.7+noise(flow*2.4)*.3;
		n += .11*sin(p.x*46.+sin(p.y*8.+t*9.)*1.5+t*3.);
		float fuel = mask(TEXTURE,sheet_uv,vec2((n-.5)*12.,6.+n*17.),px);
		float near_fuel = mask(TEXTURE,sheet_uv,vec2((n-.5)*6.,6.),px);
		float tongue = smoothstep(.04,.73,max(near_fuel*.87,fuel))*smoothstep(.19+.17*(1.-near_fuel),.68,n)*status.g;
		float sparks = smoothstep(.85,.98,noise(vec2(p.x*27.,p.y*12.+t*10.)))*fuel;
		tongue = max(tongue,sparks*status.g)*(1.-smoothstep(.33,.85,p.y));
		float hot = smoothstep(.28,.79,n+.17*edge);
		vec3 flame = mix(vec3(.97,.087,.012),vec3(1.,.83,.22),hot*hot*hot);
		col = mix(col,flame,status.g*(.13+.5*hot+.19*edge));
		extra += flame*tongue;
		halo += tongue;
	}
	if(status.a>.001) {
		float step_id = floor(t*9.);
		float arc = 0.;
		for(int i=0;i<2;i++) {
			float x = i==0 ? p.x : p.y;
			float y = i==0 ? p.y : p.x;
			float path = .5+.22*sin(t*6.+x*5.+float(i)*3.)+.39*(noise(vec2(x*12.,step_id+float(i)))-.5);
			arc = max(arc,1.-smoothstep(.003,.046,abs(y-path)));
		}
		float spark = status.a*arc;
		col *= mix(vec3(1.),vec3(.44,.52,.76),status.a*.74);
		col += vec3(.53,.77,1.)*(spark*1.49+edge*status.a*.23);
		float corona = rim*status.a*(.23+.66*arc);
		extra += vec3(.27,.56,1.)*corona;
		halo += corona;
	}
	float alpha = a+(1.-a)*min(1.,halo);
	vec3 rgb = (col*a+extra*(1.-a)/max(1.,halo))/max(alpha,.001);
	COLOR = vec4(rgb,alpha);
}
