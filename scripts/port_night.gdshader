shader_type spatial;
render_mode unshaded, fog_disabled;

// Ортографическая диорама. Проецируем горизонт и световую дорожку в
// координатах гавани, чтобы рябь оставалась на воде при движении камеры.
uniform float seconds;
uniform vec2 boat_a;
uniform vec2 boat_b;
uniform vec2 spot;
uniform float reveal = 1.;
varying vec2 harbor;

void vertex() {
	vec2 p = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	harbor = vec2(dot(p,vec2(.8819,-.47146)),dot(p,vec2(.47146,.8819)));
}

float rand2(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 u = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(rand2(cell),rand2(cell+vec2(1,0)),u.x),
		mix(rand2(cell+vec2(0,1)),rand2(cell+vec2(1,1)),u.x),u.y);
}

const float MOON = .94;
const vec3 PEARL = vec3(1.,.876,.63);
const vec3 AMBER = vec3(1.,.375,.079);

vec3 sky(vec2 p) {
	float y = p.y;
	float t = seconds;
	vec3 color = mix(vec3(.207,.124,.275),vec3(.006,.016,.075),smoothstep(0.,2.86,y));
	vec2 stars = p*vec2(3.9,3.8);
	float seed = rand2(floor(stars));
	float star = length(fract(stars)-.5);
	color += (.7+.25*sin(seed*320.+t*1.6))*smoothstep(.76,.99,seed)*(1.-smoothstep(.012,.103,star));
	vec2 uv = (p-vec2(MOON,1.43))/1.21;
	float r = length(uv);
	color += vec3(.51,.43,.42)*exp(-r*r*1.15)+vec3(.43,.29,.145)*exp(-abs(r-1.)*7.);
	// Мягкие лунные моря, подсвеченная кромка и тонкая облачность.
	float maria = noise(uv*3.1)+.27*noise(uv*9.)+.13*noise(uv*24.);
	float shade = .16*smoothstep(.57,.89,maria)+.06*uv.y;
	vec3 disc = vec3(1.09,.98,.745)-vec3(.48,.84,1.)*shade+.13*smoothstep(.90,1.,r);
	color = mix(color,disc,1.-smoothstep(.981,1.004,r));
	float cloud = noise(p*vec2(.52,6.)+vec2(.061*t,0.))+.26*noise(p*vec2(1.4,14.)+vec2(t*.09,.3));
	color = mix(color,vec3(.29,.29,.47),.27*smoothstep(.81,1.09,cloud));
	for (int i=0;i<2;i++){
		float u = p.x*(1.9-.48*float(i))+12.3*float(i);
		float h = (.17+rand2(vec2(floor(u),5.))*.83)*(.95-.37*float(i))*smoothstep(.66,3.2,abs(p.x-MOON));
		if (y<h) {
			color = mix(vec3(.074,.073,.166),vec3(.021,.034,.092),float(i));
			vec2 windows = vec2(u*4.,y*9.);
			float win = rand2(floor(windows));
			if(win>.68 && fract(windows.x)<.45 && fract(windows.y)<.42 && y<h-.09)
				color += AMBER*(win-.53);
		}
	}
	return color;
}

float pool(vec2 p,vec2 light,float shake){
	vec2 d = p-light;
	return exp(-abs(d.x+shake*.19)*3.95-max(d.y,0.)*.83)*smoothstep(-.3,.21,d.y);
}

void fragment() {
	vec2 p = harbor;
	float d = p.y+8.08;
	float t = seconds;
	if (d<0.) {
		ALBEDO = sky(vec2(p.x,-d*.555));
	} else {
		// Вдали рябь мельче. Гребни отражают свет луны и огни с причалов.
		float wave = noise(vec2(p.x*1.37,d*3.7-t*.59));
		float roll = noise(vec2(p.x*.62+t*.07,d*1.82+t*.23));
		float row = d*(24.-.43*d)+2.4*wave+1.2*roll;
		float chop = noise(vec2(p.x*2.9-t*.29,row+t*1.18));
		float shake = (wave-.5)*2.+(chop-.5)*1.12;
		float crest = smoothstep(.57,.86,chop+wave*.19);
		float line = smoothstep(.79,.91,chop+wave*.19);
		vec3 color = mix(vec3(.031,.065,.155),vec3(.006,.016,.063),smoothstep(0.,8.,d));
		color += vec3(.017,.041,.092)*(.56*roll+.38*wave+.55*line);
		float dx = abs(p.x-MOON+shake*(.43+.037*d));
		float path = exp(-dx*dx/(.43+d*.067));
		color += vec3(.096,.074,.115)*exp(-dx*.75);
		color += PEARL*(.125+.48*crest+.73*line)*path*(1.-.72*smoothstep(3.,16.,d));
		float lights = pool(p,boat_a,shake)+pool(p,boat_b,shake)
			+pool(p,vec2(-6.78,-4.18),shake)+pool(p,vec2(8.06,-5.0),shake)
			+pool(p,vec2(-5.84,.12),shake)+pool(p,vec2(4.92,5.25),shake);
		color += AMBER*lights*(.08+.68*crest+.41*line)*reveal;
		color += PEARL*exp(-length((p-spot)*vec2(.71,1.1)))*(.15+.35*crest)*reveal;
		float shore = rand2(vec2(floor(p.x*4.+.39*shake),8.));
		color += AMBER*step(.74,shore)*exp(-1.16*d)*(.12+.46*crest);
		ALBEDO = color;
	}
}
