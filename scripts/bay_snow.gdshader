shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float seconds;
varying float opacity;
varying float soft;

void vertex() {
	// Один MultiMesh, у каждой снежинки своя скорость и фаза покачивания.
	vec4 seed = INSTANCE_CUSTOM;
	float phase = seed.x*6.283185;
	float h = fract(seed.y-seconds*(.095+.080*seed.z));
	float y = h*10.-1.4;
	float wind = .55*sin(seconds*.64+phase)+.23*sin(seconds*1.49+phase*2.);
	vec3 drift = vec3(3.2*(1.-h)+wind,y,.42*cos(seconds*.8+phase));
	vec4 center = VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz+drift,1.);
	float near_layer = 1.-smoothstep(11.,19.,-center.z);
	float diameter = (.036+.059*seed.w*seed.w)*(1.+near_layer*1.25);
	soft = .20+.19*near_layer;
	opacity = smoothstep(0.,.11,h)*(1.-smoothstep(.88,1.,h))*
		(.49+.45*seed.z)*(1.-near_layer*.45);
	VERTEX = vec3(center.xy+VERTEX.xy*diameter,center.z);
	MODELVIEW_MATRIX = mat4(1.);
}
void fragment() {
	float r = length(UV-.5);
	ALBEDO = vec3(.84,.95,1.);
	ALPHA = (1.-smoothstep(.49-soft,.50,r))*opacity;
}
