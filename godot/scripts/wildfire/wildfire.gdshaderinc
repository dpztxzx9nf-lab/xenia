// The wildfire on the land: the same front as Wildfire.arrival(). wildfire_view.gd sets all of it.
// xy: where it started, in the scene. z: seconds it has been spreading. w: how much of its trail shows.
global uniform highp vec4 wildfire_at;
// xy: the way of the wind. z: 1 while it burns, 0 once the rain has it.
global uniform vec4 wildfire_way;

// Seconds since the fire got here, less than 0 where it has not been.
float wildfire_age(vec2 p) {
	if (wildfire_at.w <= 0.0) {
		return -1000.0;
	}
	vec2 off = p - wildfire_at.xy;
	if (dot(off, off) > 9000000.0) {
		return -1000.0;
	}
	const float A = 0.62;
	const float C = 0.48;
	const float B = 0.36;
	const float LEFT = 1.0 - C * C / (A * A);
	float u = dot(off, wildfire_way.xy);
	float v = dot(off, vec2(wildfire_way.y, -wildfire_way.x));
	float lean = u * C / (A * A);
	float even = (sqrt(lean * lean + LEFT * (u * u / (A * A) + v * v / (B * B))) - lean) / LEFT;
	float uneven = 0.4 * sin(off.x * 0.013 + 1.7 * sin(off.y * 0.009)) + 0.2 * sin(off.y * 0.031 + off.x * 0.011 + 2.0);
	return wildfire_at.z - even - 50.0 * min(even / 100.0, 1.0) * (0.6 + uneven);
}

// How black it is, 0 to 1. `pattern` is noise from 0 to 1, for a ragged edge.
float wildfire_char(float age, float pattern) {
	return smoothstep(-2.0 + pattern * 14.0, 6.0 + pattern * 18.0, age) * wildfire_at.w;
}

// What still glows in the ash.
float wildfire_ember(float age, float pattern) {
	return smoothstep(0.0, 5.0, age) * (1.0 - smoothstep(30.0, 150.0, age)) * smoothstep(0.66, 0.9, pattern) * wildfire_way.z;
}
