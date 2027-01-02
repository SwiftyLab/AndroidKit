#version 450
// One DrawItem per instance (VulkanRenderer's Instance layout), four strip vertices per quad.

layout(location = 0) in vec4 inM0;      // Matrix4 rows: local points -> device pixels
layout(location = 1) in vec4 inM1;
layout(location = 2) in vec4 inM2;
layout(location = 3) in vec4 inM3;
layout(location = 4) in vec4 inRect;    // x, y, width, height in local points
layout(location = 5) in vec4 inRadii;   // top-left, top-right, bottom-right, bottom-left
layout(location = 6) in vec4 inColor;   // premultiplied
layout(location = 7) in vec4 inClip;    // minX, minY, maxX, maxY in device pixels
layout(location = 8) in vec4 inParams;  // border width, shadow sigma, shadow knockout (1 or 0), device pixels per point
layout(location = 9) in vec4 inUV;      // u0, v0, u1, v1
layout(location = 10) in vec4 inKind;   // kind (0 color, 1 texture, 2 shadow, 3 backdrop, 4 color matrix, 5 blur), nearest sampling, knockout offset or blur step
layout(location = 11) in vec4 inClipRadii; // the clip's corner radii in device pixels: TL, TR, BR, BL

// The draw list's size in pixels, and the cosine and sine of the swapchain's pre-rotation (clockwise).
layout(push_constant) uniform Push { vec2 viewport; vec2 rotation; } push;

layout(location = 0) out vec2 vLocal;
layout(location = 1) flat out vec4 vRect;
layout(location = 2) flat out vec4 vRadii;
layout(location = 3) flat out vec4 vColor;
layout(location = 4) flat out vec4 vClip;
layout(location = 5) flat out vec4 vParams;
layout(location = 6) flat out vec4 vUV;
layout(location = 7) flat out vec4 vKind;
layout(location = 8) noperspective out vec2 vDevice; // the draw list's device pixels, for the clip
layout(location = 9) flat out vec4 vClipRadii;

void main() {
    // The area to cover: a shadow's rect grown by 3 sigma, anything else by a device pixel for antialiasing.
    float grow = inKind.x == 2.0 ? inParams.y * 3.0 : 1.0 / max(inParams.w, 1e-3);
    vec4 r = vec4(inRect.xy - grow, inRect.zw + 2.0 * grow);
    vec2 corner = vec2(float(gl_VertexIndex & 1), float(gl_VertexIndex >> 1));
    vec2 local = r.xy + corner * r.zw;
    // Rows stored row-major read as columns, so M * p is Core Animation's p x M.
    mat4 m = mat4(inM0, inM1, inM2, inM3);
    vec4 p = m * vec4(local, 0.0, 1.0);
    vec2 clip = vec2(p.x * 2.0 / push.viewport.x - p.w, p.y * 2.0 / push.viewport.y - p.w);
    // Pre-rotation: turn the upright picture to the display's orientation.
    float c = push.rotation.x, s = push.rotation.y;
    gl_Position = vec4(c * clip.x - s * clip.y, s * clip.x + c * clip.y, 0.0, p.w);
    vDevice = p.xy / p.w;

    vLocal = local;
    vRect = inRect;
    vRadii = inRadii;
    vColor = inColor;
    vClip = inClip;
    vParams = inParams;
    vUV = inUV;
    vKind = inKind;
    vClipRadii = inClipRadii;
}
