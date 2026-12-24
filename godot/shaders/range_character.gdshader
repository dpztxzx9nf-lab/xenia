shader_type spatial;
render_mode specular_disabled, diffuse_burley;
uniform bool small_body;
uniform bool shell;
uniform vec4 skin_color : source_color;
uniform vec4 shirt_color : source_color;
uniform vec4 canvas_color : source_color;
varying vec3 p;
void vertex() { p = vec3(UV2,UV.x); }
void fragment() {
	float a = abs(p.x);
	float y = p.y;
	float neck = small_body ? 1.448 : 1.486;
	float waist = small_body ? .949 : .972;
	float cuff = small_body ? .340 : .420;
	float top = small_body ? 1.774 : 1.819;
	// Body is kept under the clothes. Only the exposed skin is shown.
	// A crew neck: a shallow round curve, level across the front.
	float collar = neck + .017 + a*a*2.7 + max(p.z,0.0)*.16;
	bool head = a < .145 && y > collar;
	bool arms = a > cuff;
	bool clothing = !(head || arms);
	if (y < .115 || shell != clothing) { discard; }
	if (head && y > top - mix(.131,.064,smoothstep(-.095,.08,p.z)) && a < .079) { discard; }
	vec3 c = skin_color.rgb;
	if (clothing) {
		bool tee = y > waist + .012;
		c = tee ? shirt_color.rgb : canvas_color.rgb;
		if (tee && (y < waist+.029 || a > cuff-.017 || (y > collar - .017 && a < .13))) {
			c *= .82;
		}
		if (!tee && y < .164) { c *= .88; }
	}
	ROUGHNESS = 1.0;
	ALBEDO = c;
}
