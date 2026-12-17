shader_type canvas_item;
render_mode unshaded;

// Each row spans one animation. Coordinates stay local to the cell.
float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
vec3 heat(float v) {
	return mix(mix(vec3(.74,.13,.055),vec3(1,.55,.08),smoothstep(.05,.58,v)),
		vec3(1,.98,.73),smoothstep(.52,.93,v));
}
void fragment() {
	vec2 grid = UV * vec2(12,4);
	vec2 p = fract(grid)*2.0-1.0;
	float t = floor(grid.x)/12.0;
	float row = floor(grid.y);
	float r = length(p);
	float a = atan(p.y,p.x);
	float n = noise(p*4.0+vec2(t*3.0,0))*.68+noise(p*9.0+t*5.0)*.32;
	vec4 col;
	if (row < .5) {
		// Flame points right. The long, turbulent tail trails the core.
		float x = p.x-.42;
		float d = length(vec2(x*(x<0.0?.73:2.1),p.y*1.66+(n-.5)*max(-x,0.0)));
		float v = 1.0-d+(n-.5)*.56;
		col = vec4(heat(v*1.22),smoothstep(.04,.4,v));
	} else if (row < 2.5) {
		bool blast = row>1.5;
		if (!blast) {
			vec2 q = p+vec2(0,t*.22);
			q.x *= 1.36;
			q.y += .23;
			float d = length(q)+(n-.5)*.44;
			float v = 1.0-d/(.35+.5*sqrt(t))-.32*t;
			vec3 fire = mix(heat(v*1.55+.23-t*.46),vec3(.32,.21,.19),smoothstep(.38,.98,t));
			col = vec4(fire,smoothstep(-.14,.18,v)*(1.0-smoothstep(.38,1.0,t)));
		} else {
			// Torn, uneven burst: lopsided lobes and a broken shock front instead
			// of a round fireball and a full circle.
			vec2 q = p+vec2(sin(a*2.0+t*3.0),cos(a*3.0-t*2.0))*(.055+.095*t);
			q.y -= t*.11;
			float rr = length(q);
			float aa = atan(q.y,q.x);
			float lobes = .76+.20*sin(aa*3.0+.6+t*1.5)+.13*cos(aa*5.0-1.1-t*2.0);
			float spread = (.19+.45*sqrt(t))*lobes;
			float n2 = noise(q*5.0+vec2(t*2.3,-t*1.7))*.7+noise(q*11.0+t*4.0)*.3;
			float body = 1.0-rr/max(spread,.08)+(n2-.5)*.36-.30*t;
			float ring_r = .21+.47*sqrt(t);
			float ring_band = 1.0-smoothstep(.006,.046,abs(rr-ring_r+.035*sin(aa*4.0-t*3.0)));
			float broken = smoothstep(-.08,.36,sin(aa*3.0+.8+t*1.2)+(n2-.5)*1.1);
			float ring = ring_band*broken*smoothstep(.03,.22,t);
			vec3 fire = mix(heat(body*1.5+.2-t*.48),vec3(.30,.20,.18),smoothstep(.36,.96,t));
			float alpha = max(smoothstep(-.12,.16,body),ring*.82);
			col = vec4(mix(fire,vec3(1,.84,.52),ring*.72),alpha*(1.0-smoothstep(.42,1.0,t)));
		}
	} else {
		float rays = pow(abs(cos(3.0*a+1.3*t)),12.0);
		float v = 1.0-r/(.26+.64*rays*(1.0-t)+.14*n);
		col = vec4(mix(vec3(1,.54,.13),vec3(1,1,.88),smoothstep(.0,.35,v)),smoothstep(-.2,.18,v));
	}
	col.a *= 1.0-smoothstep(.89,1.0,max(abs(p.x),abs(p.y)));
	COLOR = col;
}
