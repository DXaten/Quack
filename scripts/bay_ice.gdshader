shader_type spatial;
// Локальные грани пластин и общий рисунок в мировых координатах.
// Одна и та же полоса отражения проходит через мостки и площадку.
uniform float seconds;
uniform vec3 trail[16];
varying vec3 world;
varying float top;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top = NORMAL.y;
}

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 u = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(cell),hash(cell+vec2(1,0)),u.x),
		mix(hash(cell+vec2(0,1)),hash(cell+vec2(1,1)),u.x),u.y);
}
// Разность расстояний до двух ближайших центров даёт тонкую сеть
// ломаных линий под поверхностью, её видимость меняется с глубиной.
float fissures(vec2 p) {
	float first = 8.;
	float next = 8.;
	for (int x=-1; x<=1; x++) {
		for (int y=-1; y<=1; y++) {
			vec2 off = vec2(float(x),float(y));
			vec2 cell = floor(p)+off;
			vec2 d = off+.12+.76*vec2(hash(cell),hash(cell+17.))-fract(p);
			float dist = dot(d,d);
			next = min(next,max(dist,first));
			first = min(first,dist);
		}
	}
	return 1.-smoothstep(.0,.034,next-first);
}

void fragment() {
	vec2 p = world.xz;
	float cloud = noise(p*2.6);
	vec2 grain = vec2(noise(p*13.),noise(p*6.+4.3))-.5;
	float crack = fissures(p*1.72+grain*.04)*smoothstep(.3,.7,cloud);
	float frost = noise(p*42.)*smoothstep(.62,.95,cloud);
	vec3 deep = mix(vec3(.032,.27,.48),vec3(.16,.62,.86),cloud);
	vec3 pale = vec3(.68,.97,1.);
	float diagonal = dot(p,vec2(.91,.42))+.035*grain.x+.08*cloud;
	float slide = diagonal+.24*sin(seconds*.72);
	float bands = abs(fract(slide*.69)-.50);
	float sheen = (1.-smoothstep(.022,.072,bands))*.46 +
		(1.-smoothstep(.002,.021,abs(bands-.089)))*.34;
	float flash = pow(max(0.,cos(4.5*diagonal-seconds*1.09)),16.)*.34;
	float glint = pow(max(0.,cos(p.x*3.1-p.y*2.4+seconds*.74)),9.)*.22;
	// Следы обрезаются самой геометрией льда. Соседние участки не
	// соединяются на старте следующей записи или после падения.
	float nearest = 10.;
	float age = 10.;
	for (int i=1;i<16;i++) {
		vec3 b = trail[i];
		vec3 a = trail[i-1];
		vec2 v = b.xy-a.xy;
		float t = clamp(dot(p-a.xy,v)/max(dot(v,v),.00001),0.,1.);
		float dist = length(p-a.xy-t*v);
		if (dist < nearest && dot(v,v)>.00001) {
			nearest = dist;
			age = seconds-mix(a.z,b.z,t);
		}
	}
	float tracks = (1.-smoothstep(.004,.036,abs(nearest-.145)))*(1.-smoothstep(.15,.83,age));
	float opacity = clamp(sheen+glint+flash+crack*.38+frost*.29+tracks,.0,1.);
	vec3 color = mix(deep,pale,opacity);
	// Размытый золотой отсвет под Кряком, вытянутый по направлению взгляда.
	vec2 rel = p-trail[0].xy;
	vec2 axis = vec2(.471,.882);
	vec2 spot = vec2(dot(rel,axis)-.32,dot(rel,vec2(axis.y,-axis.x)));
	float shine = (1.-smoothstep(.0,.11,seconds-trail[0].z))*
		(1.-smoothstep(.05,.46,length(spot*vec2(.79,1.45)+grain*.04)));
	color = mix(color,vec3(.95,.60,.11),.38*shine);
	if (top<.98) {
		color = mix(vec3(.015,.26,.54),pale,.23+max(0.,top)*.7+grain.y*.15);
	}
	ALBEDO = color*.70;
	EMISSION = color*.56;
	ROUGHNESS = .08+.27*frost;
	SPECULAR = .92;
	NORMAL = normalize(NORMAL+vec3(grain.x,grain.y,.0)*.05);
}
