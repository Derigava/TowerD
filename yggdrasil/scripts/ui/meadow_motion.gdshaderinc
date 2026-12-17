// Coordinates are in board cells, even while panning or zooming.
uniform vec4 impulses[8]; // xy origin, z age, w signed strength (cold < 0)
uniform int impulse_count;
uniform float wind;
uniform float clock;
uniform vec2 ground_origin;
uniform vec2 ground_size;
uniform bool climate_on;
uniform sampler2D climate : filter_linear,repeat_disable;

float breeze(vec2 p) {
	float front = p.x*.92+p.y*.49-clock*1.85;
	float gust = .5+.5*sin(front*.54+sin(p.y*.8-clock*.4));
	return wind*(.18+gust*(.63+.32*sin(front)+.19*sin(p.x*3.1-clock*3.6+p.y)));
}

// xy displacement, z wave crest. The recoil trails the outward impulse.
vec3 wake(vec2 p) {
	vec3 sum = vec3(0.);
	for(int i=0;i<impulse_count;i++) {
		vec4 hit = impulses[i];
		vec2 d = p-hit.xy;
		float r = length(d);
		float delay = hit.z-r*.205;
		if(delay>0. && delay<.66) {
			float pulse = sin(delay*12.)*(1.-smoothstep(.02,.65,delay));
			// Only combo impulses have magnitude above one.
			float reach = abs(hit.w)>1. ? 3.6 : .85;
			float weight = pulse*(1.-smoothstep(.25,reach,r))*hit.w;
			sum += vec3(d/max(.21,r)*weight,abs(weight));
		}
	}
	return clamp(sum,vec3(-1.),vec3(1.));
}
