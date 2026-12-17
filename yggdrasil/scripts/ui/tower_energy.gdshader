shader_type canvas_item;
render_mode unshaded, blend_disabled;

// One transparent layer per assembly, composited in tower depth order.
uniform vec4 ranks[80];
uniform vec4 flow[80];
uniform vec4 accent[80];
uniform vec4 axis[80];
uniform float clock;
varying vec2 atlas_pos;
varying vec3 ink;
void vertex() {
	atlas_pos = VERTEX/144.;
	ink = COLOR.rgb;
}
float line(float d,float width) {
	return 1.-smoothstep(width*.24,width,abs(d));
}
void fragment() {
	int i = int(floor(atlas_pos.x)+10.*floor(atlas_pos.y));
	vec2 p = (fract(atlas_pos)-.5)*1.52;
	vec4 g = ranks[i];
	vec4 f = flow[i];
	vec4 mount = axis[i];
	vec4 second = accent[i];
	float load = smoothstep(0.,1.,f.x);
	float blast = f.y*f.y;
	float link = f.w;
	float rank = max(max(g.x,g.y),g.z);
	float radius = length(p);
	float angle = atan(p.y,p.x+.00001);
	float wave = .5+.5*cos(TAU*(f.z+radius*2.1)-angle*3.);
	float gain = .075+.64*load+.22*rank+.45*link+.52*g.w;
	vec3 hue = mix(ink,second.rgb,link*(.6+.38*cos(3.*angle-clock*4.)));
	float heart = .033+.03*g.x+.031*load+.041*blast+.019*link;
	float core = 1.-smoothstep(heart*.14,heart,radius);
	float haze = exp(-radius*radius/(.012+.027*load+.015*g.x));
	float power = gain*(core*.74+haze*.34)+blast*haze;
	// Energy runs from the base up the painted metal, following bright edges.
	vec4 skin = texture(TEXTURE,UV);
	float material = second.a*skin.a;
	float sweep = line(fract(p.y*1.46+f.z)-.5,.115);
	float raised = smoothstep(.20,.67,max(max(skin.r,skin.g),skin.b));
	power += material*(.1+.57*raised)*(.14+load*.56+g.w*.6+link*.36)*(.33+.67*sweep);
	// Two strands rise from the socket and converge just before discharge.
	float height = clamp(p.y/mount.z,0.,1.);
	float sheath = sin(PI*height);
	float lane = (.085+.058*g.z)*sheath;
	float turn = height*3.8+f.z*TAU;
	float current = 0.;
	for(int j=0;j<2;j++) {
		float side = j==0 ? -1. : 1.;
		float x = side*lane*(.64+.36*cos(turn));
		float pulse = pow(.5+.5*cos(TAU*(height+f.z+.46*float(j))),3.);
		current += line(p.x-x,.014+.008*g.x)*(.14+.86*pulse);
	}
	current *= sheath*(.18*rank+.57*load+.75*link+.47*g.w);
	hue = mix(hue,second.rgb,clamp(current*link,0.,1.));
	power += current;
	float reach = .17+.079*g.z+.05*link+.025*mount.w;
	float inlet = reach*(1.-.66*load);
	float path = line(radius-inlet,.02+.006*g.x)*(.14+.86*pow(wave,3.));
	power += path*gain*(.22+.42*load);
	// Counter-rotating fragments on the outer edge mark linked towers.
	float path2 = line(radius-reach,.014)*smoothstep(.22,.94,sin(angle*4.+clock*3.));
	power += path2*(.21*g.z+.71*link+.16*mount.w);
	vec2 base = (p-vec2(0.,mount.z))*vec2(1.,1.65);
	float arc = line(length(base)-(.249+.06*g.z),.021);
	float a = atan(base.y,base.x+.00001);
	float fill = 1.-smoothstep(load*TAU,load*TAU+.18,abs(a)*2.);
	power += arc*(.11*rank+.29*load*fill+.39*link+.42*g.w);
	if(length(mount.xy)>.01) {
		float along = clamp(dot(p,mount.xy)/dot(mount.xy,mount.xy),0.,1.);
		float d = length(p-along*mount.xy);
		float feed = line(d,.026+.012*g.x)*line(along-load,.28);
		power += feed*load*.76+exp(-length(p-mount.xy)*22.)*(blast+load*load*.53);
	}
	float surge = line(radius-(.055+.32*(1.-f.y)),.023)*blast;
	power += surge*.79;
	float alpha = clamp(power,0.,.87);
	vec3 color = mix(hue,vec3(1.,.98,.84),smoothstep(.65,1.53,power));
	COLOR = vec4(color,alpha);
}
