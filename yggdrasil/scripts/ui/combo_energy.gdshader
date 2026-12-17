shader_type canvas_item;
render_mode unshaded, blend_disabled;

varying vec2 cell;
varying vec2 recipe;
void vertex() {
	cell = VERTEX/224.;
	recipe = UV;
}
const vec3 FIRE = vec3(1.,.225,.035);
const vec3 GOLD = vec3(1.,.655,.114);
const vec3 ICE = vec3(.18,.82,1.);
const vec3 ARC = vec3(.26,.4,1.);
const vec3 RAY = vec3(.10,1.,.66);
const vec3 LEAF = vec3(.47,.91,.11);
const vec3 VENOM = vec3(.74,1.,.065);
const vec3 HEX = vec3(.89,.14,.92);
const vec3 BLOOD = vec3(1.,.045,.19);
const vec3 VOID = vec3(.39,.16,.91);
const vec3 WHITE = vec3(1.,.97,.8);
float sq(float x) {return x*x;}
vec2 rot(vec2 p,float a) {return vec2(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);}
vec2 unit(float a) {return vec2(cos(a),sin(a));}
float hash(vec2 p) {
	vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float mist(vec2 p) {
	vec2 i=floor(p),f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
float stroke(float d,float w) {return 1.-smoothstep(w*.18,w,abs(d));}
float glow(float d,float w) {return 1./(1.+sq(d/w)*3.);}
float lit(float d,float w) {return stroke(d,w)+.52*glow(d,3.6*w);}
// Local X goes from emitter to receiver. Y is distance across the flow.
vec3 flow(int id,float x,float y,float t) {
	float edge=sin(PI*x);
	float f=fract(x-t*1.65);
	float shot=glow(f-.45,.085);
	float n=mist(vec2(x*7.-t*4.,y*4.+t));
	float dust=mist(vec2(x*26.-t*13.,y*12.));
	float gas=clamp(.64*n+.36*dust-.85*abs(y)+.22,0.,1.);
	float zig=(mist(vec2(x*13.,floor(t*16.)))-.5)*edge;
	float arc=lit(y-zig,.054);
	float line=lit(y,.065);
	float wave=sin(x*13.-t*8.)*edge;
	float plume=smoothstep(.14,.75,gas-.31*x);
	float filament=lit(y-wave*.32,.09);
	float seed=glow(length(vec2((f-.45)*4.,y-wave*.28)),.15);
	float veins=lit(y-(n-.5)*.64,.085);
	float fire=smoothstep(.19,.7,gas-.19*x);
	vec3 heat=mix(FIRE,GOLD,fire*fire)*fire;
	// Split laser, rocket exhaust and tracer rounds travel along the perimeter.
	if(id==0) return RAY*line+GOLD*shot*glow(y,.43)*3.+ARC*lit(abs(y)-.36*edge,.065);
	if(id==1) return VOID*(gas+filament)+ARC*arc+RAY*line*shot;
	if(id==2) return heat+ICE*veins*(1.-fire)+WHITE*arc*shot;
	if(id==3) return LEAF*veins*(1.-x)+GOLD*seed*2.+GOLD*filament*.38;
	if(id==4) return mix(VENOM,GOLD,smoothstep(.23,.72,x))*gas+GOLD*step(.66,dust)*plume*2.+WHITE*seed;
	// Ice facets grow out from the spine, tapering to the tip.
	float tooth=abs(fract(x*7.+y*.69)-.5);
	float crystal=(1.-smoothstep(.3,.39,abs(y)*(.6+x)+tooth*.54))*mix(.45,1.,step(.25,tooth));
	if(id==5) return ICE*crystal+WHITE*line*(1.-x)+ARC*glow(y,.52)*(.55+.3*sin(t*3.));
	if(id==6) return RAY*line+FIRE*plume+GOLD*lit(abs(y)-x*.6,.045)*shot;
	if(id==7) return LEAF*veins+VENOM*(gas*gas+seed)+GOLD*step(.78,dust)*plume;
	if(id==8) return BLOOD*filament+HEX*lit(y+wave*.32,.12)+WHITE*seed;
	if(id==9) return RAY*line*(2.-x)+heat*.56+RAY*lit(abs(y)-.33*x,.06);
	if(id==10) return ARC*arc+heat+ICE*lit(y+zig,.04)*shot;
	if(id==11) return heat+GOLD*lit(y-(dust-.5)*x,.085)*shot*2.;
	if(id==12) return GOLD*line*(shot+.18)+FIRE*glow(y,.39)*step(.7,fract(x*8.))*edge;
	if(id==13) return FIRE*gas+WHITE*line+GOLD*veins*shot;
	if(id==14) return RAY*lit(y-wave*.19,.06)+VOID*lit(y+wave*.19,.08)+WHITE*glow(f-.67,.08)*line;
	if(id==15) return HEX*veins+RAY*line*(1.-x)+BLOOD*gas*x;
	if(id==16) return ICE*crystal*(.58+.42*sin(t*9.-x*5.))+WHITE*arc+ARC*gas;
	if(id==17) return ARC*arc+GOLD*lit(y+zig,.08)*shot*2.+ICE*glow(y,.35)*shot;
	if(id==18) return VOID*gas+HEX*filament*(.4+x)+ICE*seed;
	if(id==19) return HEX*veins*(1.-x)+BLOOD*gas+WHITE*shot*line;
	if(id==20) return HEX*filament+VENOM*(seed*2.+plume);
	if(id==21) return BLOOD*(filament*.6+gas)+WHITE*seed*1.4;
	if(id==22) return VOID*lit(y+wave*.29,.11)+HEX*filament+BLOOD*shot*line;
	if(id==23) return mix(ICE*crystal,heat*1.6,smoothstep(.18,.7,n+x*.38))+WHITE*gas*.29;
	if(id==24) return heat*1.4+GOLD*shot*veins;
	if(id==25) return LEAF*veins*1.2+GOLD*filament*(1.-x)+LEAF*plume;
	if(id==26) return heat*1.45+GOLD*veins*(1.-x)+LEAF*plume*(1.-smoothstep(.0,.28,x));
	if(id==27) return RAY*filament+LEAF*seed*2.+VOID*glow(y,.47);
	if(id==28) return mix(VENOM*gas,heat*1.6,smoothstep(.26,.64,n+.24*x))+GOLD*seed;
	return mix(LEAF,VENOM,dust)*plume+RAY*step(.79,dust)*gas;
}
void fragment(){
	vec2 uv=fract(cell);
	float y=uv.y*2.-1.;
	vec3 c=flow(int(recipe.x+.5),uv.x,y,recipe.y);
	float peak=max(c.r,max(c.g,c.b));
	float alpha=smoothstep(.05,.88,peak)*(1.-smoothstep(.69,.99,abs(y)));
	alpha*=smoothstep(0.,.045,uv.x)*(1.-smoothstep(.79,1.,uv.x));
	COLOR=vec4(mix(c/max(.55,peak),WHITE,.61*smoothstep(1.3,2.7,peak)),alpha);
}
