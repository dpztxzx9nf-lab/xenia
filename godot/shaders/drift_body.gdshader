shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform vec4 skin : source_color = vec4(.75,.53,.41,1.0);
uniform vec4 navy : source_color = vec4(.16,.23,.35,1.0);
uniform vec4 trousers : source_color = vec4(.28,.35,.45,1.0);
uniform vec4 trim : source_color = vec4(.09,.13,.21,1.0);
uniform vec4 zip : source_color = vec4(.53,.57,.62,1.0);
varying vec3 p;

void vertex() {
	p = vec3(UV2, UV.x);
}

void fragment() {
	float x = abs(p.x);
	float y = p.y;
	float front = smoothstep(.028,.072,p.z);
	float collar = 1.474 + x*.43 + max(0.0,p.z)*.19;
	bool jacket = y > .985 && x < .624 && (y < collar || x > .126);
	vec3 c = skin.rgb;
	if (jacket) {
		c = navy.rgb;
		float rib_y = 1.0 - smoothstep(.016,.022,y-.985);
		float rib_w = smoothstep(.601,.607,x);
		float rib_c = smoothstep(collar-.017,collar-.009,y)*(1.0-smoothstep(.107,.134,x));
		float rib = max(rib_y,max(rib_w,rib_c));
		c = mix(c,trim.rgb,rib*.91);
		float teeth = 1.0-smoothstep(.0015,.0034,x);
		float zip_tape = 1.0-smoothstep(.005,.008,x);
		c = mix(c,trim.rgb,zip_tape*front);
		c = mix(c,zip.rgb,teeth*front*.76);
		float pocket = (1.0-smoothstep(.002,.005,abs(y-(1.046 + .77*(x-.081))))) *
			smoothstep(.067,.078,x)*(1.0-smoothstep(.137,.152,x))*front;
		c = mix(c,trim.rgb,pocket*.8);
		float seam = (1.0-smoothstep(.001,.0035,abs(x-(.12 + (1.43-y)*.52))))*
			smoothstep(1.22,1.27,y)*(1.0-smoothstep(1.41,1.47,y))*front;
		c = mix(c,trim.rgb,seam*.30);
	} else if (y <= .985) {
		c = trousers.rgb;
		float crease = 1.0-smoothstep(.001,.009,abs(x-.114));
		c *= 1.0 + .065*crease*front*smoothstep(.11,.26,y)*(1.0-smoothstep(.70,.92,y));
	}
	ALBEDO = c;
	ROUGHNESS = .96;
}
