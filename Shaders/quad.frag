#version 450
// Shades one DrawItem: the same math as Compositor's SoftwareRenderer and SDF; keep the two in step.

layout(set = 0, binding = 0) uniform texture2D tex;
// 0 bilinear, 1 nearest, 2 trilinear over mip levels (for the backdrop); all clamp to edge.
layout(set = 0, binding = 1) uniform sampler samplers[3];

layout(location = 0) in vec2 vLocal;
layout(location = 1) flat in vec4 vRect;
layout(location = 2) flat in vec4 vRadii;
layout(location = 3) flat in vec4 vColor;
layout(location = 4) flat in vec4 vClip;
layout(location = 5) flat in vec4 vParams;
layout(location = 6) flat in vec4 vUV;
layout(location = 7) flat in vec4 vKind;
layout(location = 8) noperspective in vec2 vDevice; // the pixel's position in the draw list's device space
layout(location = 9) flat in vec4 vClipRadii;       // the clip's corner radii in device pixels: TL, TR, BR, BL

layout(location = 0) out vec4 outColor;

// Signed distance to a rounded rect centered at the origin, radii TL, TR, BR, BL, y down.
float roundedRect(vec2 p, vec2 halfSize, vec4 radii) {
    float r = p.x < 0.0 ? (p.y < 0.0 ? radii.x : radii.w) : (p.y < 0.0 ? radii.y : radii.z);
    r = min(r, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - halfSize + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Abramowitz and Stegun 7.1.26.
float erf_(float x) {
    float t = 1.0 / (1.0 + 0.3275911 * abs(x));
    float poly = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
    float y = 1.0 - poly * exp(-x * x);
    return x < 0.0 ? -y : y;
}

void main() {
    vec2 halfSize = vRect.zw * 0.5;
    vec2 center = vRect.xy + halfSize;
    float d = roundedRect(vLocal - center, halfSize, vRadii);
    float borderWidth = vParams.x, sigma = vParams.y, scale = vParams.w;

    float coverage;
    if (vKind.x == 2.0) {
        coverage = 0.5 - 0.5 * erf_(d / (sigma * 1.41421356));
        // Knocked out inside the shape that casts it, the same rect moved by vKind.zw.
        if (vParams.z > 0.0) {
            float k = roundedRect(vLocal - center - vKind.zw, halfSize, vRadii);
            coverage *= 1.0 - clamp(0.5 - k * scale, 0.0, 1.0);
        }
    } else {
        coverage = clamp(0.5 - d * scale, 0.0, 1.0);
        if (borderWidth > 0.0) coverage -= clamp(0.5 - (d + borderWidth) * scale, 0.0, 1.0);
    }
    vec2 clipHalf = (vClip.zw - vClip.xy) * 0.5;
    float cd = roundedRect(vDevice - (vClip.xy + clipHalf), clipHalf, vClipRadii);
    coverage *= clamp(0.5 - cd, 0.0, 1.0);
    if (coverage <= 0.001) discard;

    vec4 s = vColor;
    if (vKind.x == 3.0) {
        // Backdrop: the frame so far, copied at half size with mip levels (tex), blurred by sampling a level
        // about the blur's size in a 3x3 tent, then saturated. vUV: the image's size in pixels, saturation.
        vec2 size = vUV.xy;
        vec2 uv = gl_FragCoord.xy / size;
        float spread = max(sigma * 0.75, 0.5);
        float lod = max(log2(spread) - 1.0, 0.0);
        vec2 stepUV = vec2(spread) / size;
        vec4 sum = vec4(0.0);
        float weights = 0.0;
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                float w = (2.0 - abs(float(x))) * (2.0 - abs(float(y)));
                sum += w * textureLod(sampler2D(tex, samplers[2]), uv + vec2(float(x), float(y)) * stepUV, lod);
                weights += w;
            }
        }
        vec3 c = sum.rgb / weights;
        float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
        c = clamp(mix(vec3(luma), c, vUV.z), 0.0, 1.0);
        s = vec4(c, 1.0) * vColor.a;
    } else if (vKind.x == 1.0) {
        vec2 uv = mix(vUV.xy, vUV.zw, (vLocal - vRect.xy) / vRect.zw);
        vec4 t = vKind.y != 0.0 ? textureLod(sampler2D(tex, samplers[1]), uv, 0.0)
                                : textureLod(sampler2D(tex, samplers[0]), uv, 0.0);
        s *= t;
    }
    outColor = s * coverage;
}
