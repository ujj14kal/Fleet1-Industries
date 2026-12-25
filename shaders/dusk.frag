#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 extent;
uniform float night;
uniform float beam;
out vec4 fragColor;

void main() {
    vec2 p = FlutterFragCoord().xy / extent;
    if (beam > 0.5) {
        // A dipped beam has a sharp cut-off above and a much softer footprint.
        float spread = 0.035 + 0.55 * p.x;
        float d = (p.y - 0.46 - 0.48 * p.x) / spread;
        float light = smoothstep(-0.66, -0.44, d) * (1.0 - smoothstep(0.0, 0.9, d));
        light *= (1.0 - smoothstep(0.0, 1.0, p.x)) * (0.34 + 0.16 * night);
        fragColor = vec4(vec3(1.0, 0.94, 0.77) * light, light);
        return;
    }
    vec3 navy = vec3(31, 47, 88) / 255.0;
    vec3 upper = mix(vec3(110, 149, 187), vec3(14, 28, 59), night) / 255.0;
    vec3 low = mix(vec3(249, 192, 150), vec3(52, 78, 115), night) / 255.0;
    vec3 sky = mix(navy, upper, smoothstep(0.0, 0.59, p.y));
    sky = mix(sky, low, smoothstep(0.40, 0.88, p.y));
    float haze = smoothstep(0.48, 0.87, p.y) * (0.42 + 0.58 * p.x);
    sky += mix(vec3(0.15, 0.123, 0.095), vec3(0.135, 0.12, 0.09), night) * haze;
    fragColor = vec4(sky, 1.0);
}
