#include <metal_stdlib>
using namespace metal;

// 官方猫编译时去掉自定义分支，避免合成运算重排引起颜色舍入差异。
#ifndef MIKAN_CUSTOM
#define MIKAN_CUSTOM 0
#endif

struct Cap2D {
    float4 ab;     // ax, ay, bx, by
    float4 rz;     // ra, rb, az, bz
    float4 meta;   // partID, aux (spine u / leg u / tail idx)
    float4 box;    // minU, minV, maxU, maxV
};

struct Ellip2D {
    float4 c;      // cu, cv, cz, partID
    float4 q;      // Qxx, Qxy, Qyy, sDepth
    float4 w;      // wx, wy, minR, maxR
    float4 box;    // minU, minV, maxU, maxV
};

struct CatParams {
    float4 view;        // pixels, span, time, outlineFlag
    float4 counts;      // capCount, ellipCount, fieldRes, coatID
    float4 fur;         // rgb, blink
    float4 stripe;      // rgb, earMelt
    float4 rim;         // rgb, legMelt
    float4 eye;         // rgb, hollowEye
    float4 pupil;       // rgb, lookX
    float4 lid;         // rgb, lookY
    float4 fx0;         // sleep, dizzy, fall, tuck
    float4 fx1;         // left, right, hop, grip
    float4 fx2;         // happy, mouthOpen, stretch, outlineW
    float4 earTips;     // earL.u, earL.v, earR.u, earR.v
    float4 headCenter;  // u, v, w, side-sleep amount
    float4 headInv0;    // col 0 + rx
    float4 headInv1;    // col 1 + ry
    float4 headInv2;    // col 2 + rz
    float4 headFwd;      // w: yowl
    float4 headUp;       // w: jaw chatter
    float4 headRight;    // w: gaze at sparkle
    float4 backDir;      // w: paw reaches sparkle
    float4 fxPos0;      // head.u, head.v, pawL.u, pawL.v
    float4 fxPos1;      // pawR.u, pawR.v, seconds since left/right ground contact
    float4 spine[5];
    float4 legOut[4];   // paw pad orientation and visibility during a roll
    float4 shadow[8];
    float4 sAlpha[2];
    float4 tailInfo;    // tailTip.u, tailTip.v, loaf, long hair
    float4 earBase[2];
    float4 mouthInfo;   // mouthRGB, catalog accessory ID or recipe inner-ear red
    float4 keyboard;    // reveal, left and right key illumination, cat opacity
    float4 grid;        // pitch, row height, board y, foreshortening
    float4 rows[4];     // first column, last column, row y, half width
    float4 strikes;     // active key center for each paw
    float4 bubbles[5];  // position, normalized age, temporary glyph
    float4 mood;        // pupil response, tongue, belly, raised wrists
    float4 ball;        // yarn center, winding angle, visibility
    float4 props;       // box, hiss (+) or sulk (-), peek, window ledge
    float4 traits;      // coat pattern, ear size, belly roll, anonymous bubbles
    float4 clearance;   // xy pointer, z/w radii. Negative z = fine ink, negative w = lesson dot.
    float4 notchClip;   // minU, minV, maxU, maxV
    float4 coatStyle;   // 花纹、白袜、头饰、颈饰
    float4 stripe2;     // 第二斑纹 RGB、自定义标记
    float4 neckAnchor;  // 胸颈投影 u、v、深度、头部滚转角
    float4 eye2;        // 自定义右眼 RGB、异瞳开关
    float4 workPanel;   // reveal, tap index + progress, projected focus xy
    float4 expression;  // eye lead xy, signed near-eye opening, working helper mask
    Cap2D caps[56];
    Ellip2D ellips[20];
};

constant float3 kSticker = float3(0.965, 0.965, 0.953);
constant float3 kAmber = float3(0.918, 0.718, 0.235);
constant float3 kGold = float3(0.98, 0.68, 0.14);
constant float3 kDarkText = float3(0.24, 0.24, 0.26);

inline float sq(float x) { return x * x; }

inline float smin(float a, float b, float k) {
    if (k <= 0.0001) return min(a, b);
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

inline float mask(float d, float aa) {
    return 1.0 - smoothstep(-aa, aa, d);
}

inline float line2(float2 p, float2 a, float2 b) {
    float2 u = b - a;
    float l2 = dot(u, u);
    if (l2 < 1e-6) return length(p - a);
    return length(p - a - u * saturate(dot(p - a, u) / l2));
}

// Exact 2D tapered capsule (round cone) distance + depth + continuously interpolated parameter u.
inline float3 capEval(float2 p, constant Cap2D &cap) {
    float2 a = cap.ab.xy, b = cap.ab.zw;
    float r1 = cap.rz.x, r2 = cap.rz.y;
    float u0 = cap.meta.y, u1 = cap.meta.z;
    float2 pa = p - a, ba = b - a;
    float l2 = dot(ba, ba);
    if (l2 < 1e-6) {
        float dist = length(pa);
        float rMax = max(r1, r2);
        float z = (dist < rMax) ? (max(cap.rz.z, cap.rz.w) + sqrt(max(0.0, rMax * rMax - dist * dist))) : -1e5;
        return float3(dist - rMax, z, u0);
    }
    float invL = rsqrt(l2);
    float l = l2 * invL;
    float2 dir = ba * invL;
    float x = dot(pa, dir);
    float y = abs(pa.x * dir.y - pa.y * dir.x);
    float bSlope = (r1 - r2) / l;
    float d;
    if (abs(bSlope) >= 0.999) {
        d = min(length(pa) - r1, length(p - b) - r2);
    } else {
        float aSlope = sqrt(max(0.0, 1.0 - bSlope * bSlope));
        float k = aSlope * x - bSlope * y;
        if (k < 0.0) d = length(pa) - r1;
        else if (k > aSlope * l) d = length(p - b) - r2;
        else d = bSlope * x + aSlope * y - r1;
    }
    float h = saturate(x / l);
    float rh = mix(r1, r2, h);
    float dist2 = dot(pa - ba * h, pa - ba * h);
    float z = -1e5;
    if (dist2 < rh * rh) z = mix(cap.rz.z, cap.rz.w, h) + sqrt(max(0.0, rh * rh - dist2));
    float dA2 = dot(pa, pa);
    if (dA2 < r1 * r1) z = max(z, cap.rz.z + sqrt(max(0.0, r1 * r1 - dA2)));
    float2 pb = p - b;
    float dB2 = dot(pb, pb);
    if (dB2 < r2 * r2) z = max(z, cap.rz.w + sqrt(max(0.0, r2 * r2 - dB2)));
    return float3(d, z, mix(u0, u1, h));
}

// Fast distance-only evaluation for Pass 1 (field generation).
inline float capDist(float2 p, constant Cap2D &cap) {
    float2 a = cap.ab.xy, b = cap.ab.zw;
    float r1 = cap.rz.x, r2 = cap.rz.y;
    float2 pa = p - a, ba = b - a;
    float l2 = dot(ba, ba);
    if (l2 < 1e-6) return length(pa) - max(r1, r2);
    float invL = rsqrt(l2);
    float l = l2 * invL;
    float2 dir = ba * invL;
    float x = dot(pa, dir);
    float y = abs(pa.x * dir.y - pa.y * dir.x);
    float bSlope = (r1 - r2) / l;
    if (abs(bSlope) >= 0.999) return min(length(pa) - r1, length(p - b) - r2);
    float aSlope = sqrt(max(0.0, 1.0 - bSlope * bSlope));
    float k = aSlope * x - bSlope * y;
    if (k < 0.0) return length(pa) - r1;
    if (k > aSlope * l) return length(p - b) - r2;
    return bSlope * x + aSlope * y - r1;
}

// Exact analytical 2D projected ellipsoid SDF + exact closed-form Schur-complement depth!
inline float2 ellipEval(float2 p, constant Ellip2D &el) {
    float2 q = p - el.c.xy;
    float2 Qq = float2(el.q.x * q.x + el.q.y * q.y, el.q.y * q.x + el.q.z * q.y);
    float qq = dot(q, Qq);
    float r = sqrt(max(0.0, qq));
    float g = length(Qq);
    float d;
    if (r < 0.04) {
        d = -(1.0 - r) * el.w.z;
    } else {
        d = (r - 1.0) * r / max(g, 1e-5);
        d = clamp(d, -el.w.w * 1.4, 10.0);
    }
    float z = -1e5;
    if (qq < 1.0) {
        z = el.c.z + dot(el.w.xy, q) + sqrt(max(0.0, (1.0 - qq) * el.q.w));
    }
    return float2(d, z);
}

inline float ellipDist(float2 p, constant Ellip2D &el) {
    float2 q = p - el.c.xy;
    float2 Qq = float2(el.q.x * q.x + el.q.y * q.y, el.q.y * q.x + el.q.z * q.y);
    float qq = dot(q, Qq);
    float r = sqrt(max(0.0, qq));
    if (r < 0.04) return -(1.0 - r) * el.w.z;
    return clamp((r - 1.0) * r / max(length(Qq), 1e-5), -el.w.w * 1.4, 10.0);
}

// Pass 1: Build merged 2D liquid SDF on a compact grid (e.g. 192x192).
kernel void buildFields(texture2d<float, access::write> out [[texture(0)]],
                        constant CatParams &c [[buffer(0)]],
                        uint2 id [[thread_position_in_grid]]) {
    uint res = out.get_width();
    if (id.x >= res || id.y >= out.get_height()) return;
    float span = c.view.y;
    float2 uv = ((float2(id) + 0.5) / float(res) - 0.5) * float2(span, -span);

    float dBody = 10.0;
    float dLeg[4] = { 10.0, 10.0, 10.0, 10.0 };
    float dTail = 10.0;
    float dSkull = 10.0;
    float dEarL = 10.0;
    float dEarR = 10.0;
    float dRuff = 10.0;

    int capN = int(c.counts.x);
    for (int i = 0; i < capN; i++) {
        constant Cap2D &cap = c.caps[i];
        if (any(uv < cap.box.xy) || any(uv > cap.box.zw)) continue;
        int part = int(cap.meta.x);
        float d = capDist(uv, cap);
        if (part == 0) dBody = smin(dBody, d, 0.14);
        else if (part >= 1 && part <= 4) dLeg[part - 1] = smin(dLeg[part - 1], d, 0.09);
        else if (part == 5) dTail = min(dTail, d);
        else if (part == 9) dRuff = smin(dRuff,d,0.091);
    }

    int ellN = int(c.counts.y);
    for (int i = 0; i < ellN; i++) {
        constant Ellip2D &el = c.ellips[i];
        if (any(uv < el.box.xy) || any(uv > el.box.zw)) continue;
        int part = int(el.c.w);
        float d = ellipDist(uv, el);
        if (part == 6) dSkull = min(dSkull, d);
        else if (part == 7) dEarL = smin(dEarL, d, 0.055);
        else if (part == 8) dEarR = smin(dEarR, d, 0.055);
        else if (part == 9) dRuff = smin(dRuff,d,0.091);
        else if (part >= 1 && part <= 4) dLeg[part - 1] = smin(dLeg[part - 1], d, 0.085);
    }

    // Liquid metaball fusion: blend legs & head into body, and tail ONLY into rump/body (never into ears!).
    float kLeg = c.rim.w;
    float kEar = c.stripe.w;
    float dHead = smin(dSkull, min(dEarL, dEarR), kEar);
    if (c.tailInfo.w > 0) dBody = smin(dBody,dRuff,0.058);
    float dBodyTail = smin(dBody, dTail, 0.14);
    float dAll = smin(dBodyTail, dHead, 0.18);
    // Keep tail cleanly separated from skull/ears so it never webs into an ear.
    dAll = min(dAll, dTail);
    for (int i = 0; i < 4; i++) {
        dAll = min(dAll, smin(dBody, dLeg[i], kLeg));
    }
    // Pairwise mochi melt among legs when loafing/sleeping.
    float loaf = c.tailInfo.z;
    if (loaf > 0.05) {
        float kLoaf = 0.08 + 0.24 * loaf;
        float dLegs = smin(min(dLeg[0], dLeg[1]), min(dLeg[2], dLeg[3]), kLoaf);
        dAll = min(dAll, smin(dBody, dLegs, kLeg + 0.10 * loaf));
    }

    // Gently preserve soft rounded ear tips (partial blend prevents needle-sharp points!).
    float earDist = min(length(uv - c.earTips.xy), length(uv - c.earTips.zw));
    float earKeep = 0.42 * (1.0 - smoothstep(0.14, 0.42, earDist));
    float tailKeep = 0.35 * (1.0 - smoothstep(0.06, 0.22, length(uv - c.tailInfo.xy)));
    float keep = max(earKeep, tailKeep);
    if (c.tailInfo.w > 0) {
        float edge = min(dRuff, dTail);
        keep = max(keep,0.29 * (1.0 - smoothstep(0.012,0.19,abs(edge))));
    }

    out.write(float4(dAll, dAll, keep, 0.0), id);
}

// Pass 2a & 2b: Fast separable Gaussian blur on the SDF creates the signature liquid clay feel!
constant float kGauss[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };

kernel void blurFieldH(texture2d<float, access::read> src [[texture(0)]],
                       texture2d<float, access::write> dst [[texture(1)]],
                       uint2 id [[thread_position_in_grid]]) {
    uint w = src.get_width(), h = src.get_height();
    if (id.x >= w || id.y >= h) return;
    float4 center = src.read(id);
    float acc = center.x * kGauss[0];
    for (int i = 1; i < 5; i++) {
        uint lx = uint(max(0, int(id.x) - i));
        uint rx = min(w - 1, id.x + uint(i));
        acc += (src.read(uint2(lx, id.y)).x + src.read(uint2(rx, id.y)).x) * kGauss[i];
    }
    dst.write(float4(acc, center.y, center.z, 0.0), id);
}

kernel void blurFieldV(texture2d<float, access::read> src [[texture(0)]],
                       texture2d<float, access::write> dst [[texture(1)]],
                       uint2 id [[thread_position_in_grid]]) {
    uint w = src.get_width(), h = src.get_height();
    if (id.x >= w || id.y >= h) return;
    float4 center = src.read(id);
    float acc = center.x * kGauss[0];
    for (int i = 1; i < 5; i++) {
        uint uy = uint(max(0, int(id.y) - i));
        uint dy = min(h - 1, id.y + uint(i));
        acc += (src.read(uint2(id.x, uy)).x + src.read(uint2(id.x, dy)).x) * kGauss[i];
    }
    // Mix back sharp unblurred SDF around ear tips and tail tip.
    float finalD = mix(acc, center.y, center.z);
    dst.write(float4(finalD, center.y, center.z, 0.0), id);
}

// Reconstruct un-squashed 3D skull-local coordinates directly from front surface depth.
inline float3 toSkullLocal(float2 uv, float z, constant CatParams &c) {
    float3 d = float3(uv - c.headCenter.xy, z - c.headCenter.z);
    return d.x * c.headInv0.xyz + d.y * c.headInv1.xyz + d.z * c.headInv2.xyz;
}

// Map an eye decal center onto the curved ellipsoid skull surface.
inline float3 eyeSurfacePoint(float az, float el, float3 r) {
    float s = sin(az) * cos(el);
    float u = sin(el);
    float f = cos(az) * cos(el);
    float inv = rsqrt(sq(s / r.x) + sq(u / r.y) + sq(f / r.z));
    return float3(s, u, f) * inv;
}

// Paint eyes & cute tiny mouth onto the skull surface (never vanishes abruptly on turns!).
inline float3 paintFace(float3 base, float3 h, float3 r, float aa, constant CatParams &c) {
    float3 n = normalize(h / (r * r));
    float3 nCam = n.x * c.headRight.xyz + n.y * c.headUp.xyz + n.z * c.headFwd.xyz;
    if (nCam.z < 0.04) return base;

    float blink = c.fur.w;
    float happy = c.fx2.x;
    bool silver = c.tailInfo.w > 0;
    float dizzy = c.fx0.y;
    float lookX = clamp(c.pupil.w + c.expression.x, -1.0, 1.0);
    if (c.workPanel.x > 0.0) lookX = mix(lookX,0.57*c.workPanel.z,c.workPanel.x);
    float lookY = clamp(c.lid.w + c.expression.y, -1.0, 1.0);
    float hollow = c.eye.w;
    float3 pupilCol = c.pupil.rgb;
    float3 lidCol = c.lid.rgb;
    float dilation = c.mood.x;
    bool lihua = MIKAN_CUSTOM && c.traits.x == 13;
    if (c.traits.x == 7 && blink > 0.45) lidCol = float3(0.86,0.93,0.75);
    float3 col = base;

    // Two wide-set adorable oval eyes on the curved front cheeks!
    for (int side = -1; side <= 1; side += 2) {
        float s = float(side);
        float3 eyeCol = (c.traits.x == 10 && s > 0) ? float3(1.0,0.729,0.283) : c.eye.rgb;
        if (MIKAN_CUSTOM && c.stripe2.w > 0.5 && c.eye2.w > 0.5 && s > 0) eyeCol = c.eye2.rgb;
        float az = s * (silver ? 0.473 : lihua ? 0.501 : 0.535) + lookX * 0.066;
        float el = 0.045 + lookY * 0.07;
        float3 ec = eyeSurfacePoint(az, el, r);
        float3 en = normalize(ec / (r * r));
        // Tangent frame on skull at eye center.
        float3 eRight = normalize(cross(float3(0, 1, 0), en));
        float3 eUp = cross(en, eRight);
        // Only draw the eye matching the pixel's hemisphere.
        if (dot(n, en) < 0.60) continue;
        float3 ecCam = en.x * c.headRight.xyz + en.y * c.headUp.xyz + en.z * c.headFwd.xyz;
        float eyeVis = smoothstep(0.05, 0.22, ecCam.z);
        if (eyeVis <= 0.001) continue;

        float3 rel = h - ec;
        float2 uv = float2(dot(rel, eRight), dot(rel, eUp));
        float er = silver ? 0.206 : 0.189;
        // Lower the inner corner, retaining the corneal highlight.
        uv.y -= max(0.0,-c.props.y)*s*uv.x*0.194;

        if (dizzy > 0.45) {
            float rad = length(uv);
            float ang = atan2(uv.y, uv.x) + c.view.z * 7.5 * s;
            float spiral = abs(fract((rad / 0.095) - ang / 6.2831853) - 0.5) * 0.095;
            float stroke = mask(spiral - 0.022, aa * 0.9) * mask(rad - er * 1.15, aa);
            col = mix(col, lidCol, stroke * eyeVis);
            continue;
        }

        float open = clamp(1.0 - blink, 0.0, 1.0);
#if MIKAN_CUSTOM
        // Keep the classic eye math on the base pipeline. Even a zero
        // extra lid input can change rounding in the optimized composite.
        open = max(open, s*c.expression.z);
#endif
        float closedMask = max(happy, 1.0 - smoothstep(0.28, 0.55, open));
        if (closedMask > 0.5) {
            // Happy crescent / sleepy curved lid line.
            float curve = happy > 0.5 ? -2.4 * sq(uv.x) + 0.05 : 2.1 * sq(uv.x) - 0.03;
            float dLid = line2(float2(uv.x, uv.y - curve), float2(-er * 0.85, 0), float2(er * 0.85, 0)) - 0.032;
            col = mix(col, lidCol, mask(dLid, aa * 0.85) * eyeVis);
        } else {
            // Open oval eye, softly squishing with blink.
            float2 eUV = uv / float2(er * 0.98, er * 1.08 * max(0.18, open));
            float dEye = (length(eUV) - 1.0) * er;
#if MIKAN_CUSTOM
            if (lihua) {
                // Separate lid curves meet at pointed corners. Only the
                // lids tilt with the face, the slit tracks the gaze.
                float alert = (1.0-saturate(c.fx0.x))*(1.0-0.78*saturate(dilation));
                float2 v = float2(uv.x,uv.y/max(0.22,open));
                float rise = alert*s*v.x;
                float upper = v.y - 0.166 + 0.081*alert - 0.285*rise + 1.85*sq(v.x);
                float lower = -v.y - 0.134 + 0.197*rise + 2.88*sq(v.x);
                float edge = max(upper,lower)*open;
                float2 gaze = v-float2(lookX*0.054,lookY*0.031-0.009);
                float pupilW = 0.048+0.092*saturate(dilation);
                float slit = abs(gaze.x)+pupilW*sq(gaze.y/0.157)-pupilW;
                float honey = smoothstep(-0.08,0.106,-v.y);
                float3 iris = mix(eyeCol*float3(0.67,0.59,0.44),eyeCol,honey);
                iris = mix(iris,kSticker,0.38*smoothstep(0.056,0.149,-v.y));
                float3 fill = mix(iris,pupilCol,mask(slit,aa*0.81));
                float glint = min(length(gaze+float2(0.052,-0.043))-0.033,
                                  length(gaze-float2(0.064,-0.054))-0.014);
                fill = mix(fill,kSticker,mask(glint,aa*0.73)*open);
                float lineD = max(upper*open-0.041,lower*open-0.022);
                col = mix(col,lidCol,mask(lineD,aa)*eyeVis);
                col = mix(col,fill,mask(edge,aa*0.9)*eyeVis);
            } else
#endif
            if (silver || c.traits.x == 9) {
                // Inked upper lid, a narrow olive iris and two points of light.
                float2 circle = uv / float2(1.0,max(0.14,open));
                float radius = length(circle);
                float d = (radius - er) * max(0.25,open);
                bool blue = c.traits.x == 6 || c.traits.x == 9 || (c.traits.x == 10 && s < 0);
                float3 shade = c.traits.x == 10 ? float3(0.617,0.33,0.1) : float3(0.474,0.527,0.292);
                float3 iris = mix(blue ? float3(0.119,0.32,0.58) : shade,eyeCol,smoothstep(-0.097,0.098,-uv.y));
                iris = mix(iris,blue ? float3(0.76,0.99,1.0) : float3(0.951,0.850,0.490),0.37 * smoothstep(0.09,0.2,-uv.y));
                float2 offset = float2(lookX * 0.048,lookY * 0.031 + 0.006);
                float2 pupil = circle - offset;
                float pupilD = length(pupil * float2(1.026-0.12*dilation,0.963)) - (0.134+0.024*dilation);
                float3 fill = mix(iris,pupilCol,mask(pupilD,aa*0.86));
                float spark = min(length(pupil + float2(0.047,-0.065)) - 0.036,
                                  length(pupil - float2(0.044,-0.048)) - 0.015);
                fill = mix(fill,float3(1,0.995,0.97),mask(spark,aa*0.69) * open);
                col = mix(col,lidCol,mask(d - (uv.y > 0 ? 0.029 : 0.020),aa)*eyeVis);
                col = mix(col,fill,mask(d,aa*0.76)*eyeVis);
            } else if (hollow > 0.5) {
                // Iconic black cat hollow amber ring eye!
                float outer = mask(dEye - 0.015, aa * 0.85);
                float inner = mask(dEye + 0.052-0.029*dilation, aa * 0.85);
                float ring = saturate(outer - inner);
                col = mix(col, pupilCol, inner * eyeVis);
                col = mix(col, eyeCol, ring * eyeVis);
                col = mix(col, kSticker, mask(length(uv-float2(-0.047,0.064))-0.031,aa)*open*eyeVis);
            } else {
                // Warm orange/pastel cat: crisp dark rim, bright cream sclera, big dark pupil + tiny glint!
                float outlineM = mask(dEye - 0.019, aa * 0.85);
                float scleraM = mask(dEye + 0.015, aa * 0.85);
                float2 pOff = float2(lookX * 0.035, lookY * 0.025);
                float2 pUV = (uv - pOff) / float2(er * (0.72+0.17*dilation), er * (0.79+0.093*dilation) * max(0.2, open));
                float dPupil = (length(pUV) - 1.0) * er * 0.68;
                float pupilM = mask(dPupil, aa * 0.85);
                float glintM = mask(length(uv - pOff - float2(-0.047, 0.055)) - 0.034, aa * 0.75);
                col = mix(col, lidCol, outlineM * eyeVis);
                col = mix(col, eyeCol, scleraM * eyeVis);
                col = mix(col, pupilCol, pupilM * eyeVis);
                col = mix(col, float3(1.0, 0.99, 0.95), glintM * eyeVis * open);
            }
        }
    }

    // Subtle tiny cat mouth ('w' or cute small meow oval) on front/3-quarter view only.
    if (c.headFwd.z > 0.25 && h.z > 0.2 && h.y < -0.10) {
        float mouthVis = smoothstep(0.25, 0.58, c.headFwd.z) * (1.0 - 0.56 * c.fx0.x);
        float2 m = float2(h.x, h.y + 0.257);
        float2 nose = float2(abs(h.x), h.y + 0.192);
        float tri = max(nose.x - 0.045 - 0.72 * nose.y, max(nose.y - 0.032, -nose.y - 0.046));
        if (silver || lihua) {
            float noseD = max(nose.x - 0.069 - 0.77*nose.y,max(nose.y-0.035,-nose.y-0.076));
            float3 noseCol = mix(float3(0.305,0.151,0.17),float3(0.642,0.347,0.346),smoothstep(-0.05,0.036,nose.y));
            if (lihua) noseCol = mix(c.lid.rgb,float3(0.786,0.394,0.286),mask(noseD+0.018,aa));
            col = mix(col,noseCol,mask(noseD,aa*0.84)*mouthVis);
        } else {
            col = mix(col, mix(c.lid.rgb, float3(0.93, 0.39, 0.32), 0.49), mask(tri, aa) * mouthVis);
        }
        float openM = c.fx2.y;
        if (openM > 0.2) {
            float wide = smoothstep(1.0,1.7,openM);
            float2 jawCenter = m + float2(0.0,0.071*wide);
            float dOpen = length(jawCenter / float2(0.088+0.053*wide, 0.095*openM))-1.0;
            float pink = mask(length((jawCenter+float2(0.0,0.15))*float2(0.83,1.0))-0.091,aa);
            float3 jawColor = mix(c.mouthInfo.rgb,float3(0.994,0.505,0.569),wide*pink);
            col = mix(col,jawColor,mask(dOpen * (0.08+0.047*wide),aa)*mouthVis*smoothstep(0.2,0.45,openM));
        } else {
            float2 mq = float2(abs(m.x), m.y);
            float arc = abs(length(mq - float2(0.068, 0.030)) - 0.068);
            float dW = max(arc, mq.y - 0.025);
            dW = max(dW, mq.x - 0.135);
            float pout = line2(float2(mq.x,mq.y + 1.54*sq(mq.x)+0.024),float2(0,0),float2(0.104,0));
            float stroke = mix(dW,pout,max(0.0,-c.props.y)) - 0.017;
            col = mix(col, c.lid.rgb, mask(stroke, aa * 0.85) * mouthVis * 0.88);
        }
        if (c.props.y > 0.001) {
            float2 jaw = float2(abs(m.x),m.y+0.062);
            float openJaw = length(jaw*float2(0.79,1.08))-0.139;
            float teeth = max(abs(jaw.x-0.092)-0.018-0.37*jaw.y,abs(jaw.y-0.036)-0.069);
            float3 pink = mix(float3(0.31,0.145,0.193),float3(1.0,0.56,0.61),
                              mask(length(jaw+float2(0.0,0.157))-0.10,aa));
            col = mix(col,mix(pink,kSticker,mask(teeth,aa)),mask(openJaw,aa)*c.props.y*mouthVis);
        }
        if (c.mood.y > 0.001) {
            float2 p = m + float2(0.0,0.037 + 0.061*c.mood.y);
            float tongue = length(p*float2(1.0,0.92))-0.076*c.mood.y;
            col = mix(col,float3(0.97,0.498,0.568),mask(tongue,aa)*mouthVis);
            col = mix(col,c.mouthInfo.rgb,mask(tongue,aa)*mask(abs(p.x)-0.008,aa)*mouthVis*0.45);
        }
        if (!silver && h.z>0.08) {
            float2 q = float2(abs(h.x),h.y);
            float whiskers = min(line2(q,float2(0.337,-0.273),float2(0.758,-0.322)),
                                 line2(q,float2(0.327,-0.327),float2(0.665,-0.473)));
            float3 ink = c.traits.x==7 || lihua || hollow>0.5 ? float3(0.90,0.84,0.79) : c.rim.rgb;
            col = mix(col,ink,0.64*mask(whiskers-0.011,aa)*mouthVis);
        }
    }

    return col;
}

// Layered soft projected floor shadow (flat, clean sticker aesthetic).
inline float evalShadow(float2 uv, constant CatParams &c) {
    float s = 0.0;
    for (int i = 0; i < 8; i++) {
        float a = i < 4 ? c.sAlpha[0][i] : c.sAlpha[1][i - 4];
        if (a <= 0.001) continue;
        float4 b = c.shadow[i];
        float2 d = (uv - b.xy) / max(b.zw, float2(0.05));
        float r2 = dot(d, d);
        if (r2 < 4.5) s += a * exp(-r2 * 1.45);
    }
    return saturate(s * 1.15);
}

inline float star4(float2 p) {
    p = abs(p);
    return min(p.x * 0.40 + p.y, p.y * 0.40 + p.x) + max(p.x, p.y) * 0.09 - 0.46;
}

inline float zedSDF(float2 p) {
    return min(line2(p, float2(0.35, 0.45), float2(-0.35, -0.45)),
               length(float2(max(abs(p.x) - 0.35, 0.0), abs(p.y) - 0.45))) - 0.098;
}

// Sticker-outlined floating FX (Zzz, dizzy stars, click sparks).
inline float4 evalFX(float2 uv, constant CatParams &c, float aa) {
    float4 outFX = float4(0);
    float2 headP = c.fxPos0.xy;

    // Sleep Zzz with crisp white sticker border!
    float sleep = c.fx0.x;
    if (sleep > 0.05) {
        for (int i = 0; i < 3; i++) {
            float t = fract(c.view.z * 0.38 + float(i) / 3.0);
            float2 pos = headP + float2(0.856 + t * 0.396 + 0.08 * sin(t * 6.5), 1.22 + 1.03 * t);
            float sc = 0.19 + 0.17 * t;
            float2 q = uv - pos;
            float d = zedSDF(float2(q.x - 0.22 * q.y, q.y) / sc) * sc;
            float a = smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.72, 1.0, t)) * sleep;
            float border = mask(d - 0.055, aa) * a;
            float ink = mask(d, aa) * a;
            float4 item = float4(mix(kSticker, kDarkText, ink), border);
            item.rgb *= item.a;
            outFX = item + outFX * (1.0 - item.a);
        }
    }

    // Dizzy stars orbiting head.
    float dizzy = c.fx0.y;
    if (dizzy > 0.02) {
        for (int i = 0; i < 3; i++) {
            float ang = c.view.z * 4.4 + float(i) * 2.0943951;
            float2 pos = headP + float2(0.95 * cos(ang), 1.05 + 0.20 * sin(ang));
            float sc = 0.15 + 0.07 * sin(ang + 0.3);
            float d = star4((uv - pos) / sc) * sc;
            float border = mask(d - 0.048, aa) * dizzy;
            float fill = mask(d, aa) * dizzy;
            float4 item = float4(mix(kSticker, kGold, fill), border);
            item.rgb *= item.a;
            outFX = item + outFX * (1.0 - item.a);
        }
    }

    // Strike ages start at ground contact. A flattened ripple and short strokes fade before recoil.
    for (int side = 0; side < 2; side++) {
        float age = side == 0 ? c.fxPos1.z : c.fxPos1.w;
        if (age < 0.0 || age > 0.128 || c.fx1.w > 0.18 || c.fx0.w > 0.12 || c.fx0.y > 0.1) continue;
        float t = age / 0.128;
        float2 center = (side == 0 ? c.fxPos0.zw : c.fxPos1.xy) - float2(0, 0.12);
        float fade = (1.0 - t) * (1.0 - t);
        float2 ground = (uv - center) * float2(1.0, 2.8);
        float ring = abs(length(ground) - (0.38 + 0.39 * t));
        float alpha = mask(ring - 0.047, aa * 1.65) * fade * 0.9;
        outFX = float4(kSticker * alpha, alpha) + outFX * (1.0 - alpha);
        for (int k = 0; k < 3; k++) {
            float a = (side == 0 ? 0.22 : 2.92) + (float(k) - 1.0) * 0.52;
            float2 dir = float2(cos(a), sin(a));
            float r0 = 0.34 + 0.31 * t;
            float r1 = r0 + 0.19 * (1.0 - t * 0.5);
            float d = line2(uv, center + dir * r0, center + dir * r1) - 0.036 * (1.0 - 0.28 * t);
            float border = mask(d - 0.032, aa) * fade;
            float fill = mask(d, aa) * fade;
            float4 item = float4(mix(kSticker, kGold, fill), border);
            item.rgb *= item.a;
            outFX = item + outFX * (1.0 - item.a);
        }
    }
    return outFX;
}

// Ginkgo's mask follows the head, the saddle follows the spine and
// each plume strand carries the longitudinal parameter of its own tail joint.
constant float3 kPearl = float3(0.997,0.988,0.970);
constant float3 kSilver = float3(0.716,0.711,0.731);

inline float3 silverFace(float3 h, float aa, constant CatParams &c) {
    float2 q = float2(abs(h.x),h.y);
    float front = smoothstep(-0.04,0.385,h.z);
    float cheek = 1.0 - smoothstep(-0.145,0.215,h.y + 0.065*cos(q.x*8.0));
    float3 col = mix(kSilver,c.fur.rgb,1.0-smoothstep(0.15,0.65,q.y));
    col = mix(col,kPearl,0.83*cheek);
    float maskTop = 0.262 + 0.091*cos(7.5*q.x) - 0.31*q.x;
    float brow = 1.0 - smoothstep(maskTop-0.001,maskTop+0.157,q.y);
    col = mix(col,float3(0.954,0.944,0.922),front*brow*0.8);
    // Dark silver fork at the crown and a slender white blaze on the bridge.
    float crown = smoothstep(0.09,0.55,q.y);
    float centre = q.x - (0.024 + 0.044*crown);
    float fork = abs(q.x - 0.218 + 0.68*sq(q.y-0.22)) - 0.037*crown;
    float outer = abs(q.x - 0.142 - 0.471*q.y) - 0.044;
    float tint = max(mask(centre,aa + 0.043),mask(min(fork,max(outer,0.30-q.y)),aa+0.054)*0.51);
    col = mix(col,c.stripe.rgb,tint*smoothstep(0.104,0.394,q.y)*0.70*front);
    float bridge = q.x - (0.041 + 0.04 * (1.0-smoothstep(-0.19,0.19,q.y)));
    float blaze = mask(bridge,aa + 0.015) * (1.0 - smoothstep(0.16,0.309,q.y));
    float muzzle = (length((q - float2(0.129,-0.292))/float2(0.278,0.218))-1.0)*0.2;
    col = mix(col,kPearl,max(mask(muzzle,aa+0.016),blaze)*front);
    float streak = min(line2(q,float2(0.512,-0.075),float2(0.735,-0.112))-0.029,
                       line2(q,float2(0.538,-0.179),float2(0.788,-0.249))-0.019);
    col = mix(col,c.stripe.rgb,0.295*mask(streak,aa+0.027)*smoothstep(-0.016,0.15,h.z));
    float dots = min(length(q-float2(0.224,-0.252)),length(q-float2(0.282,-0.282)));
    col = mix(col,c.rim.rgb,mask(dots-0.013,aa)*0.75*front);
    float whisker = min(line2(q,float2(0.315,-0.293),float2(0.772,-0.363)),
                        line2(q,float2(0.318,-0.345),float2(0.652,-0.491)));
    return mix(col,c.rim.rgb,mask(whisker-0.009,aa)*0.58*front);
}

inline float3 silverCoat(int owner, float u, float2 uv, float depth, float edge,
                         float aa, constant CatParams &c) {
    float3 col = c.fur.rgb;
    // 渐层共用银杏的背部渐变，毛尖和毛根由配方指定。
    bool custom = MIKAN_CUSTOM && c.stripe2.w > 0.5;
    if (custom && owner != 0) {
        float tip = 0.0;
        if (owner == 6) {
            float3 h = toSkullLocal(uv,depth,c);
            tip = smoothstep(-0.23,0.64,h.y-0.13*h.z);
        } else if (owner == 7 || owner == 8) tip = 0.94;
        else if (owner == 5) tip = smoothstep(0.8,11.95,u);
        else if (owner <= 4) tip = 0.26*(1.0-smoothstep(0.08,0.74,u));
        return mix(col,c.stripe.rgb,tip);
    }
    if (owner == 6) return silverFace(toSkullLocal(uv,depth,c),aa,c);
    if (owner == 7 || owner == 8) return kSilver;
    if (owner == 9) {
        float underChin = 1.0 - smoothstep(0.37,0.942,length(uv-c.headCenter.xy));
        return mix(kPearl,float3(0.85,0.835,0.832),0.63*underChin);
    }
    if (owner == 5) {
        float plume = smoothstep(0.8,11.95,u);
        col = mix(float3(0.926,0.916,0.904),float3(0.521,0.508,0.539),plume);
        float strands = 1.0 - smoothstep(0.002,0.145,abs(edge));
        return mix(col,kPearl,0.27*strands);
    }
    if (owner >= 1 && owner <= 4) {
        float sock = smoothstep(0.45,0.947,u);
        float line = min(abs(u-0.53),abs(u-0.694))-0.032;
        col = mix(c.fur.rgb,kPearl,0.53+0.47*sock);
        return mix(col,c.rim.rgb,mask(line,aa*1.65)*0.093);
    }
    float f = clamp(u*4,0.0,3.999);
    int i = int(f);
    float3 mid = mix(c.spine[i].xyz,c.spine[i+1].xyz,fract(f));
    float dorsal = dot(float3(uv,depth)-mid,c.backDir.xyz);
    // A silver shaded coat is white at the roots. Only the ends on
    // top of the saddle have a smoky cast, with no tabby bands.
    float saddle = smoothstep(-0.23,0.48,dorsal + 0.035*cos(13*u) - 0.49*c.headCenter.w);
    float belly = max(c.headCenter.w,smoothstep(0.68,1.12,u)) * (1.0-smoothstep(0.23,0.97,dorsal));
    if (custom) return mix(col,c.stripe.rgb,saddle*(1.0-belly));
    col = mix(float3(0.967,0.956,0.933),kSilver,saddle);
    return mix(col,kPearl,belly);
}

// 斑块坐标随头骨和脊柱移动。四肢和尾巴共用胶囊上的纵向参数。
inline float3 customCoat(int owner, float u, float2 uv, float depth, float aa, constant CatParams &c) {
    int pattern = int(c.coatStyle.x);
    float3 col = c.fur.rgb;
    float3 h = toSkullLocal(uv,depth,c);
    bool tri = pattern == 3;
    if (pattern == 2 || tri) {
        float a = 0.0, b = 0.0;
        if (owner == 0) {
            float f = clamp(u*4.0,0.0,3.999);
            int i = int(f);
            float3 mid = mix(c.spine[i].xyz,c.spine[i+1].xyz,fract(f));
            float dorsal = dot(float3(uv,depth)-mid,c.backDir.xyz);
            float2 q = float2(u,dorsal + 0.055*cos(u*19.0));
            a = mask(length((q-float2(0.13,0.41))*float2(1.63,1.0))-0.42,aa+0.021);
            b = mask(length((q-float2(0.69,0.25))*float2(1.42,1.0))-0.39,aa+0.019);
        } else if (owner == 6) {
            float y = h.y + 0.06*cos(8.0*h.x);
            float cap = smoothstep(0.04,0.35,y + 0.78*abs(h.x) - 0.33*h.z);
            float split = smoothstep(-0.055,0.02,h.x+0.12*y);
            a = cap;
            b = tri ? cap * (1.0-split) : 0.0;
        } else if (owner == 7) a = 1.0;
        else if (owner == 8) b = 1.0;
        else if (owner == 5) {
            a = 1.0;
            b = smoothstep(6.9,7.6,u);
        }
        col = mix(col,c.stripe.rgb,a);
        col = mix(col,tri ? c.stripe2.rgb : c.stripe.rgb,b);
    } else if (pattern == 4) {
        float amount = 0.0;
        if (owner == 6) {
            float face = length((h.xy+float2(0,0.11))*float2(0.9,1.1));
            amount = smoothstep(0.25,0.46,h.z)*(1.0-smoothstep(0.26,0.69,face));
        } else if (owner == 7 || owner == 8) amount = 1.0;
        else if (owner >= 1 && owner <= 4) amount = smoothstep(0.65,0.96,u);
        else if (owner == 5) amount = smoothstep(5.0,10.0,u);
        col = mix(col,c.stripe.rgb,amount);
    }
    return col;
}

#if MIKAN_CUSTOM
// Li Hua uses the same local coordinates for the catalog and workshop. Marks
// travel with the forehead, spine, limbs and tail, even in a curled pose.
inline float3 lihuaCoat(int owner, float u, float2 uv, float z, float edge, float aa, constant CatParams &c) {
    float3 fur = c.fur.rgb;
    float3 ink = c.stripe.rgb;
    float3 sand = mix(fur,float3(0.995,0.903,0.742),0.76);
    float3 col = fur;
    if (owner == 6) {
        float3 h = toSkullLocal(uv,z,c);
        float2 q = float2(abs(h.x),h.y);
        float front = smoothstep(0.05,0.44,h.z);
        float crown = smoothstep(0.18,0.68,q.y);
        col = mix(fur,ink,0.46*crown+0.26*(1.0-front));
        float bridge = length((q+float2(0,0.127))*float2(1.13,0.69));
        float3 copper = saturate(fur*float3(1.22,0.93,0.70));
        col = mix(col,copper,front*(1.0-smoothstep(0.082,0.283,bridge)));
        float brow = length((q-float2(0.408,0.033))*float2(0.94,1.05));
        col = mix(col,sand,0.84*front*(1.0-smoothstep(0.204,0.326,brow)));
        // The two branches of the M taper towards the nose and the temples.
        float fork = abs(q.x-0.12*crown+0.026*sin(9.2*q.y))-0.039*crown-0.018;
        float tine = abs(q.x-0.164-0.129*crown+0.40*sq(q.y-0.47))-0.006-0.062*crown;
        float dash = abs(q.x-0.267-0.53*(q.y-0.266))-0.071*crown;
        float marks = max(mask(fork,aa)*smoothstep(0.116,0.275,q.y),
                          mask(tine,aa)*smoothstep(0.115,0.284,q.y));
        marks = max(marks,mask(dash,aa)*smoothstep(0.325,0.474,q.y));
        float fan = smoothstep(0.46,0.795,q.x);
        float temple = abs(q.y-0.092-0.076*sin(9.24*(q.x-0.54)))-0.022-0.021*fan;
        float cheek = abs(q.y+0.139-1.25*sq(q.x-0.49)+0.025*sin(14.0*q.x))-0.039*fan-0.016;
        float cheek2 = abs(q.y+0.288-0.86*sq(q.x-0.41)+0.018*sin(12.0*q.x))-0.039*fan-0.008;
        float side = mask(min(temple,min(cheek,cheek2)),aa+0.006)*smoothstep(0.46,0.568,q.x);
        float browInk = abs(q.y-0.128-0.53*(q.x-0.234)+1.6*sq(q.x-0.335));
        float lifted = mask(browInk-0.021,aa+0.006)*smoothstep(0.18,0.28,q.x)*(1.0-smoothstep(0.36,0.53,q.x));
        col = mix(col,ink,max(max(marks,side),lifted*0.49*(1.0-c.fur.w))*smoothstep(-0.24,0.236,h.z));
        float nape = mask(min(q.x-0.058,abs(q.x-0.195-0.10*q.y)-0.048),aa+0.014);
        col = mix(col,ink,0.72*nape*smoothstep(-0.35,0.56,q.y)*smoothstep(-0.08,0.46,-h.z));
        float chin = 1.0-smoothstep(-0.56,-0.31,q.y+0.67*sq(q.x));
        float snout = length((q-float2(0.123,-0.306))*float2(0.83,1.18));
        float cream = max(chin,1.0-smoothstep(0.184,0.259,snout));
        col = mix(col,mix(sand,kPearl,0.31+0.63*chin),cream*front);
        float dots = min(length(q-float2(0.197,-0.255)),length(q-float2(0.272,-0.29)));
        col = mix(col,ink,0.72*front*mask(dots-0.018,aa));
    } else if (owner == 0) {
        float f = clamp(u*4,0.0,3.999);
        int k = int(f);
        float3 mid = mix(c.spine[k].xyz,c.spine[k+1].xyz,fract(f));
        float back = dot(float3(uv,z)-mid,c.backDir.xyz);
        float saddle = smoothstep(0.12,0.55,back);
        col = mix(fur,sand,0.72*(1.0-smoothstep(-0.42,-0.11,back)));
        col = mix(col,ink,0.52*saddle);
        // A dark dorsal line fans into narrow, slightly hooked mackerel bars.
        float bend = u+0.18*back-0.425*sq(back)+0.023*sin(13.0*u+4.3*back);
        float bands = abs(fract(bend*5.0+0.07)-0.5)*0.20;
        float bars = mask(bands-0.033-0.023*saddle+0.008*sin(16.3*bend),aa*0.76+0.008);
        bars *= smoothstep(-0.24,0.13,back)*smoothstep(0.018,0.104,u)*(1.0-smoothstep(0.91,0.99,u));
        col = mix(col,ink,0.88*bars);
    } else if (owner >= 1 && owner <= 4) {
        // Four spine + three neck capsules precede five per leg in RigPacking.
        // Blend the joint parameter with the 3D shoulder-to-wrist projection
        // to keep each band rounded where adjacent capsule ends overlap.
        int start = 7+5*(owner-1);
        float3 root = float3(c.caps[start].ab.xy,c.caps[start].rz.z);
        float3 axis = float3(c.caps[start+4].ab.zw,c.caps[start+4].rz.w)-root;
        float l2 = max(0.001,dot(axis,axis));
        float projected = dot(float3(uv,z)-root,axis)/l2;
        float wrap = mix(u,clamp(projected,u-0.18,u+0.18),0.74*smoothstep(0.11,0.52,l2));
        wrap -= 0.028*smoothstep(-0.03,0.245,-edge);
        float band = min(abs(wrap-0.485)-0.064,abs(wrap-0.695)-0.052);
        band = min(band,min(abs(wrap-0.274)-0.059,abs(wrap-0.876)-0.033));
        col = mix(fur,sand,0.38*smoothstep(0.74,0.99,u));
        col = mix(col,ink,0.89*mask(band,aa*1.15+0.012)*smoothstep(-0.052,0.041,-edge)*(1.0-smoothstep(0.911,0.993,u)));
    } else if (owner == 5) {
        float rings = abs(fract((u+0.16)/2.24)-0.5)*2.24;
        col = mix(fur,ink,max(0.91*mask(rings-0.47,aa*3.5+0.10),smoothstep(9.42,10.1,u)));
    } else if (owner == 7 || owner == 8) {
        float height = toSkullLocal(uv,z,c).y;
        col = mix(fur,ink,0.29+0.51*smoothstep(0.33,0.925,height));
    } else if (owner == 9) {
        col = sand;
    }
    // Continue the curved saddle stripes across the haunch. Anchor them
    // on the pelvis so the hind-leg flexion does not slide them along the flank.
    if (owner == 0 || owner == 3 || owner == 4) {
        float3 hip = float3(uv,z)-c.spine[0].xyz;
        float down = -dot(hip,c.backDir.xyz);
        float3 along = normalize(c.spine[1].xyz-c.spine[0].xyz+float3(0,0,0.0001));
        float arc = dot(hip,along)+0.49*sq(down+0.13);
        float bar = min(abs(arc+0.162)-0.078,abs(arc+0.39)-0.058);
        float fade = (1.0-smoothstep(0.13,0.49,down))*smoothstep(-0.66,-0.48,down);
        col = mix(col,ink,0.84*mask(bar,aa+0.024)*fade);
    }
    // The neck and the very top of the forelegs share the same collar arcs.
    if (owner <= 2) {
        float3 bib = float3(uv,z)-c.headCenter.xyz;
        float r = length(bib);
        float collar = mask(min(abs(r-0.873)-0.059,abs(r-1.053)-0.031),aa+0.025);
        float chest = smoothstep(0.47,0.92,u);
        if (owner != 0) chest = 1.0-smoothstep(0.24,0.46,u);
        col = mix(col,ink,0.82*chest*collar);
    }
    return col;
}
#endif

// Markings are in skull and spine coordinates so they follow head turns,
// breathing and each bend of the waist, including when the cat rolls over.
inline float3 markedCoat(int owner, float u, float2 uv, float z, float aa, constant CatParams &c) {
    bool cloud = c.traits.x == 6;
    bool tux = c.traits.x == 7;
    bool patches = c.traits.x == 8;
    bool siamese = c.traits.x == 9;
    bool gold = c.traits.x == 11;
    float3 ink = float3(0.208,0.182,0.176);
    float3 milk = float3(0.996,0.963,0.907);
    float3 base = c.fur.rgb;
    if (owner == 6) {
        float3 h = toSkullLocal(uv,z,c);
        float2 q = float2(abs(h.x),h.y);
        float visible = smoothstep(0.015,0.34,h.z);
        float blaze = mask(q.x+0.59*h.y-0.178-0.24*smoothstep(0.05,0.36,-h.y),aa+0.016);
        float chin = 1-smoothstep(-0.44,-0.11,h.y+0.17*sq(q.x));
        if (siamese) {
            float veil = length((q+float2(0.0,0.072))*float2(0.87,1.06));
            float brow = 1.0-smoothstep(0.076,0.39,length((q-float2(0.381,0.013))*float2(0.81,0.96)));
            float snout = 1.0-smoothstep(0.08,0.52,veil);
            float points = (1.0-smoothstep(0.234,0.658,veil))*0.85;
            base = mix(base,c.stripe.rgb,max(max(snout,points),0.91*brow)*smoothstep(-0.23,0.411,h.z));
        } else if (gold) {
            float crown = smoothstep(0.228,0.62,q.y);
            float forehead = abs(q.x-0.156-0.101*crown);
            float marks = min(q.x-0.066*crown,forehead-0.052*crown);
            float sideMark = abs(q.y-0.56*(q.x-0.64)+0.155)-0.042;
            float stripes = max(mask(marks,aa)*smoothstep(0.226,0.379,h.y),
                                mask(sideMark,aa)*smoothstep(0.49,0.665,q.x));
            base = mix(base,c.stripe.rgb,0.91*stripes);
            base = mix(base,milk,max(chin,mask(length((q-float2(0.138,-0.292))*float2(0.77,1.0))-0.207,aa))*visible);
        } else if (c.traits.x == 12) {
            base = mix(base,float3(0.888,0.831,0.837),0.72*visible*chin);
        } else if (cloud) {
            float shading = smoothstep(0.23,0.72,q.x+0.39*q.y);
            base = mix(float3(0.668,0.712,0.776),c.stripe.rgb,0.81*shading);
            base = mix(base,kPearl,max(blaze,chin)*visible);
        } else if (tux) {
            float bib = 1.0-smoothstep(-0.06,0.02,q.y+1.04*q.x-0.12);
            float cheek = mask(length((q-float2(0.152,-0.335))*float2(1,1.16))-0.255,aa);
            base = mix(base,kPearl,max(bib,max(cheek,chin))*visible);
        } else if (patches) {
            float orange = length((h.xy-float2(-0.579,0.535))*float2(0.86,1.13))-0.56;
            float black = length((h.xy-float2(0.662,0.446))*float2(0.89,1.04))-0.52;
            base = mix(milk,c.stripe.rgb,mask(orange+0.048*cos(10*h.x),aa));
            base = mix(base,ink,mask(black+0.065*sin(8*h.y),aa));
            base = mix(base,c.stripe.rgb,mask(length(h.xy-float2(0.576,-0.25))-0.114,aa)*visible);
        } else {
            float muzzle = mask(length((q-float2(0.112,-0.308))*float2(0.85,1.17))-0.219,aa);
            base = mix(base,milk,0.22*muzzle*visible);
        }
    } else if (owner==7 || owner==8) {
        if (cloud || siamese) base = c.stripe.rgb;
        if (patches) base = owner == 7 ? ink : c.stripe.rgb;
    } else if (owner == 9) {
        base = kPearl;
    } else if (owner == 5) {
        if (cloud) base = mix(float3(0.796,0.825,0.862),c.stripe.rgb,smoothstep(0.3,9.7,u));
        if (patches) base = mix(ink,c.stripe.rgb,smoothstep(7.5,8.5,u));
        if (siamese) base = mix(base,c.stripe.rgb,smoothstep(-1.51,3.9,u));
        if (gold) base = mix(base,c.stripe.rgb,max(smoothstep(9.82,10.33,u),0.87*smoothstep(-0.23,0.31,-cos(u*2.08))));
    } else if (owner == 0) {
        float f = clamp(u*4,0.0,3.999);
        int k = int(f);
        float3 mid = mix(c.spine[k].xyz,c.spine[k+1].xyz,fract(f));
        float3 radial = float3(uv,z)-mid;
        float back = dot(radial,c.backDir.xyz);
        float3 axis = normalize(c.spine[k+1].xyz-c.spine[k].xyz+float3(0,0,0.0001));
        float flank = dot(radial,cross(axis,c.backDir.xyz));
        if (siamese) base = mix(base,c.stripe.rgb,0.13*smoothstep(-0.29,0.56,back-u*0.42));
        if (gold) {
            float waves = cos((u+0.054*back)*25.13);
            base = mix(base,c.stripe.rgb,0.83*smoothstep(0.29,0.67,waves)*smoothstep(-0.161,0.354,back));
            base = mix(base,milk,1.0-smoothstep(-0.41,-0.181,back));
        }
        if (cloud) base = mix(kPearl,float3(0.747,0.787,0.846),smoothstep(-0.2,0.47,back-0.38*u));
        if (tux) base = mix(base,kPearl,smoothstep(0.68,0.89,u-0.78*back-0.32*abs(flank)));
        if (patches) {
            float2 q = float2(u,flank);
            float saddle = mask(length((q-float2(0.25,0.18))*float2(1.57,0.91))-0.47,aa);
            float patch = mask(length((q-float2(0.79,-0.29))*float2(1.62,0.96))-0.46,aa);
            base = mix(base,ink,saddle*smoothstep(-0.34,0.0,back));
            base = mix(base,c.stripe.rgb,patch*smoothstep(-0.26,0.05,back));
        }
    } else if (siamese) {
        base = mix(base,c.stripe.rgb,smoothstep(0.31,0.912,u));
    } else if (gold || tux) {
        base = mix(base,kPearl,smoothstep(0.62,0.77,u));
    } else if (patches && owner==3) {
        base = mix(c.stripe.rgb,base,smoothstep(0.12,0.55,u));
    }
    return base;
}

inline float roundRect(float2 p, float2 size, float radius) {
    float2 d = abs(p) - size + radius;
    return length(max(d, 0.0)) + min(max(d.x,d.y),0.0) - radius;
}

// A tiny round-ended monoline alphabet in a 6 by 8 grid. Each decimal pair
// is one point, 99 lifts the pen and 98 ends the path. No fonts to load.
constant uchar letters[26][16] = {
    {8,30,68,99,15,55, 98}, // A
    {8,0,40,61,63,44,4,99,44,65,67,48,8, 98}, // B
    {61,50,20,1,7,18,58,67, 98}, // C
    {8,0,40,62,66,48,8, 98}, // D
    {60,0,8,68,99,4,54, 98}, // E
    {60,0,8,99,4,54, 98}, // F
    {61,50,20,1,7,18,58,67,64,34, 98}, // G
    {0,8,99,4,64,99,60,68, 98}, // H
    {10,50,99,30,38,99,18,58, 98}, // I
    {20,60,66,48,28,6, 98}, // J
    {0,8,99,60,4,68, 98}, // K
    {0,8,68, 98}, // L
    {8,0,34,60,68, 98}, // M
    {8,0,68,60, 98}, // N
    {20,40,61,67,48,28,7,1,20, 98}, // O
    {8,0,40,61,63,45,5, 98}, // P
    {20,40,61,67,48,28,7,1,20,99,45,68, 98}, // Q
    {8,0,40,61,63,44,4,99,34,68, 98}, // R
    {61,50,20,1,3,14,54,65,67,58,18,7, 98}, // S
    {0,60,99,30,38, 98}, // T
    {0,6,28,48,66,60, 98}, // U
    {0,38,60, 98}, // V
    {0,18,34,58,60, 98}, // W
    {0,68,99,60,8, 98}, // X
    {0,34,60,99,34,38, 98}, // Y
    {0,60,8,68, 98}, // Z
};

inline float letterInk(float2 p, int glyph, float aa) {
    if (glyph < 0) return 0.0; // privacy-cleared bubble
    if (glyph < 1 || glyph > 26) {
        float2 h = float2(abs(p.x),p.y);
        return mask(line2(h,float2(0, -0.20),float2(0.196,0.124))-0.21,aa);
    }
    float d = 2.0;
    float2 last = 0;
    bool pen = false;
    for (uint i=0; i<16; i++) {
        int n = int(letters[glyph-1][i]);
        if (n == 98) break;
        if (n == 99) { pen = false; continue; }
        float2 point = float2(n/10-3,4-n%10) * 0.104;
        if (pen) d = min(d,line2(p, last, point));
        last = point;
        pen = true;
    }
    return mask(d - 0.106,aa);
}

inline float4 soaps(float2 uv, constant CatParams &c, float aa) {
    float4 layer = 0;
    if (c.keyboard.x <= 0.001) return layer;
    for (uint i=0; i<5; i++) {
        float4 bubble = c.bubbles[i];
        float t = bubble.z;
        if (t <= 0.0 || t >= 1.0) continue;
        float radius = mix(0.083,0.408,smoothstep(0.0,0.24,t)) + 0.063*t;
        float2 p = (uv - bubble.xy) / radius;
        if (any(abs(p)>1.28)) continue;
        float wobble = 0.048*sin(18*t + bubble.x);
        float2 s = p * float2(1+wobble,1-wobble);
        float d = length(s);
        float a = aa/radius;
        float fade = smoothstep(0.0,0.10,t)*(1-smoothstep(0.11,1.0,t))*c.keyboard.x;
        float rim = smoothstep(0.64,1.0,d);
        float3 film = mix(float3(0.38,0.86,0.88),float3(1.0,0.62,0.79),
                          saturate(0.55+0.38*s.x-0.47*s.y+0.16*sin(t*13)));
        film = mix(film,float3(1.0,0.95,0.70),smoothstep(0.35,0.96,-s.y-s.x*0.45)*0.80);
        float shine = mask(abs(d-0.805)-0.058,a)*smoothstep(0.94,1.09,s.y-s.x);
        shine = max(shine,mask(length(s-float2(-0.145,0.72))-0.084,a));
        float inner = mask(abs(d-0.82)-0.04,a)*smoothstep(1.0,1.13,s.x-s.y);
        float border = mask(abs(d-0.993)-0.04,a);
        float3 col = mix(float3(0.964,0.994,1.0),film,0.13+0.87*rim);
        col = mix(col,float3(1.0),saturate(shine+border*0.85+inner*0.89));
        float ink = letterInk(p,int(bubble.w),a*0.77)*smoothstep(0.05,0.16,t);
        if (bubble.w == 0 && c.traits.w > 0.5) {
            float which = floor(fract(float(i)*0.417 + 0.09)*3);
            if (which == 1) ink = mask(star4(p/0.61)*0.61,a);
            if (which == 2) {
                float fish = length((p-float2(0.096,0))*float2(0.86,1.26))-0.40;
                float fin = max(abs(p.y)+0.97*p.x+0.21,-p.x-0.58);
                ink = mask(min(fish,fin),a)*(1-mask(length(p-float2(0.283,0.041))-0.055,a));
            }
        }
        col = mix(col,bubble.w>0.5 ? float3(0.21,0.25,0.34):float3(0.93,0.44,0.56),ink);
        float alpha = fade*mask(d-1.045,a)*saturate(0.58+0.37*rim+0.51*ink+shine);
        layer = float4(col*alpha,alpha) + layer*(1.0-alpha);
    }
    return layer;
}

// Stagger the keys using the same grid that drives the wrists and bubbles.
inline float4 keyboardAt(float2 uv, constant CatParams &c, float aa) {
    float k = c.keyboard.x;
    if (k <= 0.001 || uv.y > -0.61 || uv.y < -2.40) return 0;
    float2 p = (uv + float2(0,-c.grid.z-0.41*(1-k))) / (0.68+0.32*k+0.046*sin(k*3.14159));
    p.x *= 1.0+c.grid.w*p.y;
    float boardW = c.rows[0].w*c.grid.x, boardH = 2.5*c.grid.y;
    if (abs(p.x)>boardW+0.34) return 0;
    float frame = roundRect(p+float2(0,0.051),float2(boardW+0.122,boardH+0.093),0.135);
    float top = roundRect(p-float2(0,0.028),float2(boardW+0.093,boardH+0.034),0.111);
    float border = c.view.w > 0.5 ? 0.064 : 0.018;
    float3 col = mix(kSticker,float3(0.20,0.34,0.37),mask(frame,aa));
    col = mix(col,float3(0.38,0.68,0.67),mask(frame+0.037,aa));
    col = mix(col,float3(0.61,0.84,0.81),mask(top,aa));
    int row = clamp(int(round(p.y/c.grid.y))+2,0,4);
    float colX = p.x/c.grid.x;
    float2 center;
    float width = 1.0;
    bool space = false, split = false, wide = false;
    if (row < 4) {
        float4 run = c.rows[row];
        float unit = clamp(run.x + round(colX-run.x), run.y, run.x);
        // Fill the two ends of each row with Tab, Shift, Return and Delete.
        if (colX>run.x+0.5 && run.x+0.5<run.w) {
            width = run.w-run.x-0.5;
            unit = run.w-0.5*width;
            wide = true;
        } else if (colX<run.y-0.5 && run.y-0.5 > -run.w) {
            width = run.w+run.y-0.5;
            unit = -run.w+0.5*width;
            wide = true;
        }
        center = float2(unit*c.grid.x,run.z);
    } else {
        space = abs(colX)<2.5;
        width = space ? 5.0 : 1.0;
        float unit = space ? 0.0 : sign(colX)*clamp(round(abs(colX)),3.0,7.0);
        center = float2(unit*c.grid.x,2*c.grid.y);
        split = unit == -6.0;
        if (split) center.y += p.y>center.y ? c.grid.y/4 : -c.grid.y/4;
    }
    float2 key = p - center;
    float press = max(distance(center,c.strikes.xy) < 0.01 ? c.keyboard.y : 0.0,
                      distance(center,c.strikes.zw) < 0.01 ? c.keyboard.z : 0.0);
    float2 size = float2(width*c.grid.x*0.5-0.013,c.grid.y*(split ? 0.21 : 0.42));
    float base = roundRect(key,size,split ? 0.015 : 0.030);
    float travel = (split ? 0.012 : 0.029)*(1.0-1.18*smoothstep(0.62,1.0,press));
    float cap = roundRect(key-float2(0,travel),size-float2(0.003,0.005),split ? 0.014 : 0.027);
    float keys = mask(top+0.035,aa);
    col = mix(col,float3(0.27,0.46,0.47),mask(base,aa)*keys);
    float3 plastic = space ? float3(1,0.82,0.49) : float3(0.997,0.976,0.905);
    if (wide) plastic = float3(0.81,0.91,0.94);
    if (wide && row==2 && center.x<0) plastic = float3(1,0.63,0.52);
    if (wide && row==0) plastic = float3(1,0.75,0.80);
    if (row==4 && center.x < -4.75*c.grid.x) plastic = float3(0.85,0.80,1.0);
    col = mix(col,mix(plastic,float3(1,0.42,0.095),press),mask(cap,aa*0.77)*keys);
    float rim = mask(abs(base)-0.016,aa)*press;
    col = mix(col,float3(1.0,0.82,0.26),rim);
    float alpha = mask(frame-border,aa)*k;
    float shade = mask(frame+0.036,aa+0.15)*0.21*k*(1-alpha);
    return float4(col*alpha + shade*float3(0.15,0.17,0.21),alpha+shade);
}

// The little callout is drawn with the same ink and soft outline as the cat.
inline float callInk(float2 p) {
    float2 q = p + float2(0.35,0);
    float d = line2(q,float2(-0.22,0.165),float2(0.122,0.165));
    d=min(d,line2(q,float2(-0.043,0.27),float2(-0.043,0.048)));
    d=min(d,line2(q,float2(-0.267,0.047),float2(0.256,0.047)));
    d=min(d,line2(q,float2(0.206,0.235),float2(-0.267,-0.152)));
    d=min(d,line2(q,float2(-0.072,-0.062),float2(-0.072,-0.224)));
    d=min(d,line2(q,float2(-0.05,-0.14),float2(0.18,-0.062)));
    d=min(d,line2(q,float2(-0.072,-0.224),float2(0.181,-0.224)));
    d=min(d,line2(q,float2(0.181,-0.224),float2(0.217,-0.159)));
    q = p-float2(0.35,0);
    d=min(d,abs(roundRect(q-float2(0,0.177),float2(0.176,0.071),0.015)));
    d=min(d,line2(q,float2(-0.20,0.012),float2(0.20,0.012)));
    d=min(d,line2(q,float2(-0.256,-0.091),float2(0.256,-0.091)));
    d=min(d,line2(q,float2(0,0.00),float2(-0.032,-0.129)));
    d=min(d,line2(q,float2(-0.032,-0.129),float2(-0.215,-0.258)));
    d=min(d,line2(q,float2(0,-0.102),float2(0.22,-0.256)));
    return d-0.032;
}

inline float4 expressions(float2 uv, constant CatParams &c, float aa) {
    float voice = c.headFwd.w;
    float chatter = c.headUp.w;
    float peek = c.headRight.w;
    if (voice > 0.001) {
        float2 p = (uv - float2(c.headCenter.x*0.62,1.76+0.166*voice))/(0.78+0.29*voice);
        if (abs(p.x)<1 && abs(p.y)<0.75) {
            float d = roundRect(p,float2(0.82,0.419),0.216);
            d = min(d,max(abs(p.x+0.18+0.28*p.y)+(-0.39-p.y)*0.70-0.131,abs(p.y+0.47)-0.122));
            float alpha = mask(d-0.062,aa)*smoothstep(0.0,0.55,voice);
            float3 color = mix(float3(0.43,0.23,0.15),float3(1.0,0.931,0.75),mask(d,aa));
            color = mix(color,float3(0.32,0.17,0.11),mask(callInk(p),aa*0.82));
            return float4(color*alpha,alpha);
        }
    }
    if (chatter > 0.001) {
        float2 p = uv-c.headCenter.xy;
        p.x = abs(p.x);
        float d = min(line2(p,float2(0.85,-0.30),float2(1.02,-0.35)),
                      line2(p,float2(0.77,-0.47),float2(0.90,-0.59)));
        float a = mask(d-0.083,aa)*chatter;
        return float4(mix(kSticker,kGold,mask(d-0.042,aa))*a,a);
    }
    if (peek > 0.001) {
        float side = c.headCenter.x <= 0 ? 1.0 : -1.0;
        float2 p = uv-c.headCenter.xy;
        float bat = c.backDir.w;
        p -= float2(side*(1.11+0.18*sin(c.view.z*3.3)+bat*0.31),0.85+0.16*cos(c.view.z*4.7)+0.29*bat);
        float radius = 0.36+0.062*sin(c.view.z*6.6);
        float d = star4(p/radius)*radius;
        float a = mask(d-0.054,aa)*peek;
        return float4(mix(kSticker,kGold,mask(d,aa))*a,a);
    }
    return 0;
}

inline float4 propsAt(float2 uv, constant CatParams &c, float aa, float4 body) {
    float4 result = body;
    if (c.ball.w > 0.001) {
        float2 p = uv-c.ball.xy;
        float swirl = c.ball.z;
        float2 q = float2(cos(swirl)*p.x+sin(swirl)*p.y,cos(swirl)*p.y-sin(swirl)*p.x);
        float d = length(p)-0.367;
        float coil = abs(fract((q.x+0.152+1.18*sq(q.y))*8.5)-0.5)*0.117;
        float crossCoil = abs(fract((q.y+0.87*q.x-0.72*sq(q.x))*7.9)-0.5)*0.126;
        float yarn = mix(coil,crossCoil,mask(abs(q.y-0.73*q.x)-0.176,aa));
        float3 color = mix(float3(0.973,0.441,0.421),float3(1.0,0.748,0.565),mask(yarn-0.020,aa));
        color = mix(float3(0.596,0.229,0.253),color,mask(d+0.027,aa));
        float2 stringP = float2(p.x*(c.ball.x<0.0 ? -1.0:1.0),p.y);
        float stringD = max(abs(stringP.y+0.312+0.072*sin(stringP.x*9.3+0.29*swirl))-0.026,
                            max(stringP.x+0.023,-stringP.x-0.904));
        color = mix(float3(0.894,0.346,0.335),color,mask(d,aa));
        float edge = min(d,stringD);
        float a = c.ball.w*mask(edge-0.054,aa);
        result = float4(mix(kSticker,color,mask(edge,aa))*a,a)+result*(1-a);
    }
    if (c.props.x > 0.001) {
        float reveal = c.props.x;
        float2 p = float2(uv.x,uv.y+1.47)/(0.77+0.23*reveal);
        p.y = (p.y + 0.33*(1-reveal)) / 1.19;
        float3 paper = float3(0.938,0.672,0.371);
        float3 crease = float3(0.536,0.303,0.184);
        float3 flap = float3(1.0,0.818,0.538);
        float back = roundRect(p-float2(0,1.08),float2(1.32,0.52),0.098);
        float wing = roundRect(float2(abs(p.x)-1.38,p.y-1.43+0.42*(abs(p.x)-1.38)),float2(0.36,0.16),0.077);
        float4 rear = 0;
        float d = min(back,wing);
        float3 paperBack = mix(crease,flap,mask(wing+0.04,aa));
        rear.a = reveal*mask(d-0.064,aa);
        rear.rgb = mix(kSticker,paperBack,mask(d,aa))*rear.a;
        result += rear*(1-result.a);
        float front = roundRect(float2(p.x*(1.0-0.055*p.y),p.y-0.637),float2(1.26,0.637),0.085);
        float fold = roundRect(float2(p.x,p.y-1.196),float2(1.387,0.106),0.042);
        float tape = max(abs(p.x+0.62)-0.139,0.831+0.024*cos(36*p.x)-p.y);
        float3 col = mix(paper,flap,mask(tape,aa));
        col = mix(crease,col,mask(front+0.034,aa));
        col = mix(col,crease,mask(fold,aa));
        col = mix(col,flap,mask(fold+0.033,aa));
        // A small stamped fish and the folded paper seam.
        float2 mark = p-float2(0.53,0.49);
        float fish = length(mark*float2(0.76,1.24))-0.194;
        float tail = max(abs(mark.y)+mark.x+0.175,-mark.x-0.323);
        col = mix(col,crease,mask(min(fish,tail),aa));
        col = mix(col,paper,mask(length(mark-float2(0.112,0.031))-0.033,aa));
        float edge = min(front,fold);
        float paw = min(length(uv-c.fxPos0.zw),length(uv-c.fxPos1.xy));
        float overLip = smoothstep(-0.46,-0.25,uv.y)*c.props.z;
        float a = reveal*mask(edge-0.061,aa)*(1-overLip*mask(paw-0.205,aa));
        result = float4(mix(kSticker,col,mask(edge,aa))*a,a)+result*(1-a);
    }
    return result;
}

// The fruit sits on the crown and rotates with the projected skull. The
// ribbon sits under the chin, so it turns out of view with the face.
inline float4 finery(float2 uv, constant CatParams &c, float aa) {
    float which = c.mouthInfo.w;
    if (which < 0.5) return float4(0.0);
    float2 axis = c.headUp.xy / max(0.001,length(c.headUp.xy));
    float2 across = float2(axis.y,-axis.x);
    float2 d = uv-c.headCenter.xy;
    float2 q = float2(dot(d,across),dot(d,axis));
    float fade = 1.0-smoothstep(0.07,0.72,max(c.fx0.w,c.fx0.z));
    float edge;
    float3 col;
    if (which < 1.5) {
        q.y -= c.headInv1.w + 0.128;
        float orange = length(q*float2(0.927,1.08))-0.207;
        float2 sprig = q-float2(0.093,0.204);
        float2 twig = float2(sprig.x+0.43*sprig.y,sprig.y-0.43*sprig.x);
        float leaf = length(twig*float2(0.57,1.13))-0.083;
        edge = min(orange,leaf);
        col = mix(float3(0.918,0.307,0.068),float3(1,0.732,0.107),smoothstep(-0.18,0.154,q.y-0.34*q.x));
        col = mix(col,kSticker,0.87*mask(length(q-float2(-0.091,0.073))-0.04,aa));
        col = mix(col,float3(0.243,0.592,0.211),mask(leaf,aa));
    } else {
        fade *= smoothstep(0.24,0.763,c.headFwd.z)*(1.0-smoothstep(0.02,0.53,max(c.fx0.x,c.mood.z)));
        q.y += c.headInv1.w + 0.035;
        q.x -= 0.28*c.headFwd.x;
        float2 loopQ = float2(abs(q.x),q.y);
        float loopD = length((loopQ-float2(0.148,0.0))*float2(0.896,1.149))-0.151;
        loopD = max(loopD,abs(q.y)-0.059-0.523*loopQ.x);
        float knot = length(q)-0.093;
        edge = min(knot,loopD);
        col = mix(float3(0.783,0.163,0.279),float3(1,0.456,0.49),smoothstep(0.058,0.219,loopQ.x));
        col = mix(col,float3(1,0.774,0.294),mask(knot,aa));
    }
    float a = mask(edge-0.053*c.view.w,aa)*fade;
    return float4(mix(kSticker,col,mask(edge,aa))*a,a);
}

// Trace the same soft silhouette as the coat. A hairline of cream keeps
// the dark contour readable on a dark desktop. The interior is left clear.
inline float4 hoverInk(float edge, float aa) {
    float width = max(0.018,0.99*aa);
    float core = 0.89*mask(abs(edge)-width,aa);
    float light = 0.79*mask(abs(edge-width)-width*1.28,aa)*(1.0-core);
    return float4(core*float3(0.22,0.18,0.19)+light*float3(1.0,0.97,0.88),core+light);
}

// Wrap one tinted lens around the skull. A shallow nose cutout keeps
// the muzzle visible; eye colors, pupils and blinking show through.
inline float3 workVisor(float3 color, float3 h, float3 r, constant CatParams &c, float aa) {
    if (h.z < 0.02 || abs(h.y)>0.50) return color;
    float x = h.x / r.x;
    float y = h.y - 0.025;
    float2 p = float2(abs(x)*0.86,y+0.13*x*x);
    p.y -= 0.138*(1.0-smoothstep(0.0,0.24,p.x))*(1.0-smoothstep(-0.13,0.0,y));
    float d = roundRect(p,float2(0.797,0.288),0.115);
    float k = c.workPanel.x;
    float extend = smoothstep(0.0,0.79,k);
    float reveal = mask(abs(x)-1.15*extend,aa*2.0)*k;
    float3 rim = mix(float3(0.12,0.99,0.96),float3(0.62,0.59,1.0),smoothstep(-0.58,0.87,x));
    float3 dark = float3(0.045,0.12,0.245);
    float3 lens = mix(dark,rim,0.42+0.38*y);
    float shade = 0.23+0.23*smoothstep(0.05,0.28,abs(y));
    float3 glass = mix(color,lens,shade);
    float reflection = x-0.40*y+0.44-0.14*c.workPanel.z;
    float streak = max(0.34*mask(abs(reflection)-0.048,aa),
                       0.20*mask(abs(reflection+0.132)-0.019,aa));
    glass = mix(glass,float3(0.90,1.0,1.0),streak);
    // A thin dark gasket and a luminous rail stay legible on pale and dark coats.
    glass = mix(glass,dark,mask(-d-0.008,aa));
    glass = mix(glass,rim,mask(abs(d+0.032)-0.021,aa));
    float tab = roundRect(float2(p.x-0.763,p.y-0.018),float2(0.078,0.114),0.035);
    glass = mix(glass,dark,mask(tab,aa));
    glass = mix(glass,rim,mask(tab+0.037,aa));
    return mix(color,glass,reveal*mask(min(d-0.029,tab),aa));
}

// Indentation and three run lengths, in editor columns. Only geometry is
// animated here. There is no font, text buffer or connection to user input.
constant float4 panelRows[20] = {
    float4(0,4,8,6), float4(1,3,4,3), float4(1,6,9,5), float4(2,4,3,5),
    float4(2,2,8,8), float4(1,3,0,0), float4(1,6,6,2), float4(0,2,0,0),
    float4(0,6,9,7), float4(1,2,6,0), float4(2,4,5,4), float4(2,6,3,7),
    float4(2,3,0,0), float4(1,4,8,4), float4(0,3,10,8),float4(1,7,5,0),
    float4(1,3,4,7), float4(2,3,9,3), float4(1,4,4,0), float4(0,6,3,7)
};

inline float3 scrollingStrips(float3 base, float2 p, float phase, float aa) {
    // Keep gliding between taps. Accelerate on contact, then coast back
    // to the same speed at the seam of the sixteen-tap, forty-row loop.
    float tap = fract(phase);
    float scroll = 2.5*floor(phase) + 1.8*tap + 0.7*smoothstep(0.43,0.98,tap);
    float compact = smoothstep(0.022,0.055,aa);
    float pitch = 0.164 + 0.037*compact;
    float row = floor(scroll-p.y/pitch+0.5);
    float y = p.y-(scroll-row)*pitch;
    uint id = uint(row+40.0) % 40u;
    float4 runs = panelRows[id % 20u];
    if (id >= 20u && runs.w > 0.0) runs.yw = runs.wy;

    float3 mint = float3(0.28,1.0,0.86);
    float3 pink = float3(1.0,0.55,0.75);
    float3 lilac = float3(0.77,0.65,1.0);
    float3 sky = float3(0.50,0.80,1.0);
    float3 gold = float3(1.0,0.82,0.43);
    float gap = 0.070 + 0.025*compact;
    float x = p.x+1.31-0.213*runs.x;
    float width = 0.106*runs.y;
    float3 ink = (id & 1u) == 0u ? pink : lilac;
    if (runs.z == 0.0) ink = sky;
    if (x > width+0.5*gap) {
        x -= width+gap;
        width = 0.106*runs.z;
        ink = (id & 2u) == 0u ? mint : sky;
        if (x > width+0.5*gap) {
            x -= width+gap;
            width = 0.106*runs.w;
            ink = (id & 1u) == 0u ? gold : mint;
        } else if (runs.z >= 8.0) {
            // Break up longer expressions with a short, pale segment.
            float split = 0.36*width;
            if (x < split) {
                width = split-0.5*gap;
                ink = float3(0.85,0.93,1.0);
            } else {
                x -= split+0.5*gap;
                width -= split+0.5*gap;
            }
        }
    }
    if (width <= 0.0) return base;
    float h = 0.033+0.013*compact;
    float bar = roundRect(float2(x-0.5*width,y),float2(0.5*width,h),h);
    float fade = 1.0-smoothstep(0.31,0.432,abs(p.y));
    return mix(base,ink,mask(bar,aa)*fade);
}

inline float4 workPanelAt(float2 uv, constant CatParams &c, float aa) {
    float show = c.workPanel.x;
    if (abs(uv.x)>1.78 || uv.y>0.05 || uv.y< -1.82) return 0;
    float phase = c.workPanel.y;
    float2 p = uv+float2(0,1.09);
    p.y -= 0.048*p.x*p.x;
    float2 size = float2(1.48,0.52)*float2(0.32+0.68*show,0.08+0.92*show);
    float d = roundRect(p,size,min(size.y,0.18));
    float3 mint = float3(0.24,1.0,0.91);
    float3 accent = mix(mint,float3(0.69,0.61,1.0),smoothstep(-0.9,1.44,p.x));
    float3 tint = mix(float3(0.055,0.09,0.23),float3(0.085,0.25,0.40),0.5+0.76*p.y);
    float glow = 1.0-smoothstep(0.0,0.21,abs(d));
    tint += accent*0.18*glow;
    if (d < -0.06) tint = scrollingStrips(tint,p,phase,aa);
    tint = mix(tint,accent,mask(abs(d+0.046)-0.029,aa));
    float pulse = smoothstep(0.46,0.91,fract(phase));
    float light = length(uv-c.workPanel.zw);
    float ring = mask(abs(light-0.09-0.34*pulse)-0.024,aa);
    tint += accent*(0.60*ring+0.38*(1.0-smoothstep(0.0,0.36,light)))
            *smoothstep(0.44,0.51,fract(phase))*(1.0-pulse);
    tint = mix(float3(0.06,0.15,0.25),tint,mask(d,aa));
    float inside = mask(d-0.024,aa);
    float alpha = show*(0.91*inside + 0.41*glow*(1.0-inside));
    return float4(mix(accent,min(tint,1.0),inside)*alpha,alpha);
}

#if MIKAN_CUSTOM
inline float4 workmateArt(float2 q, float2 tile, float size, constant CatParams &c, texture2d<float, access::sample> atlas) {
    float4 art = 0;
    if (max(abs(q.x-0.5),abs(q.y-0.5))<0.5) {
        // Workmates.rgba contains five separate mip levels. Restrict the
        // footprint to this character even on a narrow menu bar.
        float lod = clamp(log2(128.0*c.view.y/(c.view.x*size)),0.0,4.0);
        float pad = exp2(ceil(lod))/256.0;
        float2 atlasUV = 0.5*(tile+clamp(q,pad,1.0-pad));
        constexpr sampler artwork(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
        art = atlas.sample(artwork,atlasUV,level(lod));
    }
    return art;
}

// A single visitor uses the projected ear or paw as a moving anchor.
// grid encodes -(atlas index + 2), gesture, visibility and contact strength.
inline float4 soloFriend(float2 uv, constant CatParams &c, float aa, texture2d<float, access::sample> atlas) {
    float index = -c.grid.x-2.0;
    float2 tile = float2(fract(index*0.5)*2.0,floor(index*0.5));
    float side = 2.0*tile.x-1.0;
    float gesture = c.grid.y, show = c.grid.z, beat = c.grid.w;
    float2 pos;
    float angle = side*(0.03+0.16*beat);
    float size = 1.34;
    float4 detail = 0;
    if (gesture == 1.0) {
        // Rise behind the glass, nod toward the code and sink out of sight.
        pos = float2(side*(1.55-0.05*beat),-1.02+1.12*show-0.086*beat);
        show *= smoothstep(-0.61,-0.49,uv.y);
    } else if (gesture == 2.0) {
        float2 ear = side>0 ? c.earTips.xy : c.earTips.zw;
        pos = ear+float2(side*(0.56+0.45*(1.0-show)-0.13*beat),-0.20+0.065*beat);
        pos.x = side*max(1.34,side*pos.x);
        pos.y = min(1.42,pos.y);
        angle = -side*(0.045+0.18*beat);
    } else if (gesture == 3.0) {
        float2 paw = side>0 ? c.fxPos0.zw : c.fxPos1.xy;
        float2 touch = paw+float2(side*0.19,0.06);
        pos = mix(float2(side*(1.82+0.45*(1.0-show)),-0.16),touch+float2(side*0.39,0.02),beat);
        float2 d = abs(uv-touch);
        float star = min(d.x+0.27*d.y,d.y+0.27*d.x);
        float flash = mask(star-0.066,aa)*smoothstep(0.81,1.0,beat);
        detail = float4(1.0,0.88,0.41,1.0)*flash;
    } else {
        pos = float2(side*(1.67+0.41*(1.0-show)),0.07+0.086*beat);
        float2 d = uv-pos-float2(0,0.93);
        float2 bend = d-float2(0,0.064);
        float hook = abs(length(bend)-0.112);
        if (bend.y<0 && bend.x<0) hook = length(bend+float2(0.112,0));
        float mark = min(hook,line2(d,float2(0,-0.048),float2(0,-0.103)))-0.035;
        mark = min(mark,length(d+float2(0,0.211))-0.045);
        float alpha = mask(mark-0.035,aa)*beat;
        detail = float4(mix(float3(1.0),float3(0.24,0.14,0.36),mask(mark,aa)),1.0)*alpha;
    }
    if (show<=0.001) return 0;
    float2 axis = float2(cos(angle),sin(angle));
    float2 p = (uv-pos)/size;
    float2 q = float2(dot(p,axis),p.x*axis.y-p.y*axis.x)+0.5;
    float4 art = workmateArt(q,tile,size,c,atlas);
    return (detail+art*(1.0-detail.a))*show;
}

// Layout in projected cat units. Four non-overlapping quadrants share one
// lookup. The clock moves the orbit, the cat's gaze cues the handoff.
inline float4 workFriends(float2 uv, constant CatParams &c, float aa, texture2d<float, access::sample> atlas) {
    if (c.grid.x < -1.5) return soloFriend(uv,c,aa,atlas);
    if (abs(uv.x)<0.97 || abs(uv.x)>2.95 || uv.y>1.78 || uv.y< -1.79) return 0;
    float side = uv.x<0 ? -1.0 : 1.0;
    bool upper = uv.y> -0.056;
    float id = (upper ? 0.0 : 2.0)+(side>0 ? 1.0 : 0.0);
    // A zero mask keeps the original all-four party. A live group shows
    // only helpers with a current job, one per client drawing.
    if (c.expression.w > 0.0 && fract(floor(c.expression.w/exp2(id))*0.5) < 0.25) return 0;
    float show = smoothstep(0.045+0.106*id,0.74+0.08*id,c.workPanel.x);
    if (show<=0.001) return 0;
    float t = c.view.z;
    float beat = t*(2.34+0.17*id)+id*2.32;
    float phase = sin(1.63*t+side*1.57);
    float flight = smoothstep(-0.80,0.80,phase);
    float reach = smoothstep(0.05,0.94,upper ? phase : -phase);
    float watch = smoothstep(-0.3,0.95,side*c.workPanel.z);
    float bounce = 0.059*sin(beat);
    float x = (upper ? 1.90 : 2.05) + 0.106*cos(beat*0.64)-0.13*reach;
    float y = (upper ? 0.775 : -0.884) + bounce + (upper ? -0.066 : 0.051)*reach;
    float angle = 0.069*sin(beat-0.51)+side*(0.049*reach+0.024*watch);
    float2 axis = float2(cos(angle),sin(angle));
    float size = 1.39*(0.64+0.36*show);
    float2 p = (uv-float2(side*(x+0.24*(1.0-show)),y))/size;
    float2 q = float2(dot(p,axis),p.x*axis.y-p.y*axis.x)+0.5;
    float2 tile = float2(side>0 ? 1.0 : 0.0,upper ? 0.0 : 1.0);
    float4 art = workmateArt(q,tile,size,c,atlas);
    // Two small pulses travel between hands, pausing next to the book and
    // the star pin. The closest pulse picks up the color of the active paw.
    float2 spark = uv-float2(side*(1.47-0.21*sin(3.14159*flight)),mix(-0.79,0.62,flight));
    float light = length(spark);
    float3 tint = mix(float3(0.17,0.82,1.0),float3(0.85,0.57,1.0),0.5+0.5*side);
    float flash = (0.68+0.32*watch)*smoothstep(0.69,1.0,c.workPanel.x);
    float glow = flash*(1.0-smoothstep(0.014,0.192,light));
    float shine = flash*mask(abs(spark.x)+0.79*abs(spark.y)-0.055,aa);
    art.rgb = mix(art.rgb,tint*art.a,0.26*glow);
    art += float4(tint,1.0)*(0.80*glow*(1.0-art.a));
    return mix(art,float4(0.986,1,1,1),shine)*show;
}
#endif

inline float4 effects(float2 uv, constant CatParams &c, float aa, float4 body, float visible, float edgeSDF, float4 friends) {
    float4 board = keyboardAt(uv,c,aa);
    if (c.workPanel.x > 0.001) {
        board = workPanelAt(uv,c,aa);
        // Keep the whole forearm above the pane, even at full extension.
        float paw = min(line2(uv,c.fxPos0.zw,float2(0.40,-0.24)),
                        line2(uv,c.fxPos1.xy,float2(-0.40,-0.24)));
        board *= 1.0-visible*mask(paw-0.275,aa+0.052);
        // Reflect panel light on the underside of the chin and moving paws.
        float edge = 1.0-smoothstep(0.06,0.78,abs(uv.y+0.67));
        float shine = edge*(1.0-smoothstep(0.25,1.63,abs(uv.x)));
        body.rgb = mix(body.rgb,float3(0.42,0.97,1.0)*body.a,0.21*shine*c.workPanel.x);
    } else if (board.a > 0.001 && visible > 0.0) {
        // The rear row sits in front of the chest but under the wrists.
        // Keep the body's sticker outline from hiding the space bar.
        float2 a = uv-c.fxPos0.zw, b = uv-c.fxPos1.xy;
        // Tuck the lower part of the sticker behind the lit keycap.
        // The toe is 0.235 units above the switch at contact.
        a.y = 1.54*min(a.y,0.0);
        b.y = 1.54*min(b.y,0.0);
        float hand = 1.0 - smoothstep(0.285,0.376,min(length(a),length(b)));
        board *= 1.0 - visible * mix(1.0,hand,smoothstep(0.55,0.95,c.keyboard.x));
    }
    float4 bubbles = soaps(uv,c,aa);
    float4 under = board + body*(1.0-board.a);
#if MIKAN_CUSTOM
    if (c.grid.x < 0.0) {
        if (c.grid.y == 1.0) friends *= 1.0-board.a;
        under = friends + under*(1.0-friends.a);
    }
#endif
    if (c.props.x+c.ball.w > 0.001) under = propsAt(uv,c,aa,under);
    float4 fx = evalFX(uv,c,aa);
    float4 result = fx + under*(1-fx.a);
    if (c.mouthInfo.w > 0.5 && !(MIKAN_CUSTOM && c.stripe2.w > 0.5)) {
        float4 detail = finery(uv,c,aa);
        result = detail+result*(1.0-detail.a);
    }
    float4 expression = expressions(uv,c,aa);
    result = expression + result*(1.0-expression.a);
    // Clear the final premultiplied pixel, including the tail, shadows,
    // keyboard and bubbles. A zero width disables this for previews.
    float visibility = c.keyboard.w;
    if (c.clearance.w < 0) {
        // A high-contrast demonstration dot. Only the settings rehearsal
        // supplies a negative value, never a system pointer position.
        float radius = length(uv-c.clearance.xy);
        float edge = radius-c.clearance.z;
        float opacity = -c.clearance.w*mask(edge-0.064,aa);
        float3 color = mix(float3(0.30,0.19,0.14),float3(1.0,0.99,0.95),mask(edge-0.041,aa));
        color = mix(color,float3(1.0,0.37,0.075),mask(edge,aa));
        result = float4(color*opacity,opacity)+result*(1.0-opacity);
    } else if (c.clearance.z < 0 && c.clearance.w > 0) {
        // Crossfade the entire premultiplied composite once, including
        // keyboard, shadows and bubbles. Keep notch and typing masks last.
        // A line crossing the pointer would obscure a small close button.
        float taper = smoothstep(-c.clearance.z,-1.36*c.clearance.z,length(uv-c.clearance.xy));
        result = mix(bubbles + result*(1-bubbles.a),hoverInk(edgeSDF,aa)*taper,c.clearance.w);
        bubbles = float4(0.0);
    } else if (c.clearance.w > 0) {
        visibility *= smoothstep(c.clearance.z,c.clearance.w,length(uv-c.clearance.xy));
    }
    if (c.notchClip.z > c.notchClip.x) {
        float2 outside = max(c.notchClip.xy - uv, uv - c.notchClip.zw);
        visibility *= smoothstep(0.0, c.view.y / c.view.x, max(outside.x, outside.y));
    }
    return (bubbles + result*(1-bubbles.a))*visibility;
}

// 贴纸使用头骨的投影方向，与皮毛共用深度、描边开关、透明度和刘海裁切。
inline float4 ornament(float d, float3 ink, float aa, float border) {
    float a = mask(d-border,aa);
    float3 fill = mix(ink*0.70,ink,mask(d+0.025,aa));
    return float4(mix(kSticker,fill,mask(d,aa))*a,a);
}

inline float4 ribbon(float2 p, float aa, float border) {
    float2 q = float2(abs(p.x),abs(p.y));
    float wing = roundRect(q-float2(0.136,0),float2(0.143,0.062+0.37*q.x),0.045);
    float knot = length(p)-0.087;
    float3 red = mix(float3(0.96,0.25,0.31),float3(0.75,0.12,0.22),mask(knot,aa));
    red = mix(red,float3(1,0.67,0.56),mask(length(p-float2(-0.02,0.02))-0.033,aa));
    return ornament(min(wing,knot),red,aa,border);
}

inline float4 accessories(float2 uv, float depth, int owner, float aa, constant CatParams &c) {
    int hat = int(c.coatStyle.z), neck = int(c.coatStyle.w);
    float border = c.fx2.w*0.48;
    float2 right = float2(cos(c.neckAnchor.w),sin(c.neckAnchor.w));
    float2 up = float2(-right.y,right.x);
    float4 item = float4(0.0);
    if (neck > 0 && owner != 6 && owner != 7 && owner != 8) {
        // 坐姿胸部常被下巴挡住。沿头部局部竖轴将吊坠移到可见的颈线，侧睡时收回。
        float2 center = c.neckAnchor.xy+c.headFwd.xy*0.31;
        float drop = max(0.0,dot(center-c.headCenter.xy,up)+c.headInv1.w+0.14);
        center -= up*drop*(1.0-c.fx0.x)*(1.0-c.fx0.w);
        float2 delta = uv-center;
        float2 p = float2(dot(delta,right),dot(delta,up));
        float visibility = smoothstep(-0.52,0.04,c.headFwd.z) *
                           smoothstep(-0.10,0.09,c.neckAnchor.z+0.91-depth);
        float band = abs(p.y-0.31*sq(p.x));
        if (neck == 1) {
            float strap = max(band-0.069,abs(p.x)-0.435);
            float2 q = p+float2(0,0.114);
            float bell = length(q)-0.154;
            float3 gold = mix(kGold,float3(1.0,0.86,0.33),smoothstep(-0.11,0.09,q.y));
            float slit = min(abs(q.y+0.036)-0.015,length(q+float2(0,0.037))-0.037);
            gold = mix(gold,float3(0.47,0.22,0.10),mask(slit,aa));
            gold = mix(gold,kSticker,mask(length(q-float2(-0.045,0.069))-0.035,aa));
            item = ornament(min(strap,bell),mix(float3(0.87,0.16,0.20),gold,mask(bell,aa)),aa,border);
        } else if (neck == 2) {
            item = ribbon(p*0.88,aa,border);
        } else {
            float wrap = roundRect(float2(p.x,p.y-0.36*sq(p.x)),float2(0.49,0.13),0.10);
            float endD = line2(p,float2(0.194,-0.02),float2(0.312,-0.37))-0.109;
            float3 green = mix(float3(0.03,0.48,0.44),float3(0.16,0.72,0.63),mask(wrap,aa));
            float trim = min(abs(p.y+0.327),abs(p.y+0.387))-0.014;
            green = mix(green,kPearl,mask(trim,aa));
            item = ornament(min(wrap,endD),green,aa,border);
        }
        item *= visibility;
    }
    if (hat > 0) {
        float3 anchor = c.headCenter.xyz+c.headUp.xyz*c.headInv1.w;
        if (hat == 2) anchor += c.headRight.xyz*0.50-c.headUp.xyz*0.11;
        float2 delta = uv-anchor.xy;
        float2 p = float2(dot(delta,right),dot(delta,up));
        float4 cap = float4(0.0);
        if (hat == 1) {
            float fruit = length((p-float2(0,0.136))*float2(0.91,1.0))-0.216;
            float leaf = line2(p,float2(0.009,0.339),float2(0.148,0.408))-0.059;
            float3 orange = mix(float3(0.98,0.41,0.055),float3(1,0.69,0.13),smoothstep(-0.04,0.30,p.y));
            orange = mix(orange,kPearl,mask(length(p-float2(-0.082,0.209))-0.039,aa));
            cap = ornament(min(fruit,leaf),mix(orange,float3(0.20,0.61,0.27),mask(leaf,aa)),aa,border);
        } else if (hat == 2) {
            cap = ribbon(float2(p.x-0.24*p.y,p.y+0.24*p.x),aa,border);
        } else if (hat == 3) {
            float x = abs(p.x);
            float peaks = max(0.33-1.38*x,0.11+1.01*(x-0.116));
            float crown = max(max(p.y-peaks,-p.y-0.056),x-0.238-0.247*p.y);
            float gems = min(length(p-float2(0,0.328)),length(float2(x-0.303,p.y-0.287)))-0.047;
            float3 gold = mix(kGold,float3(1,0.87,0.23),smoothstep(0.01,0.22,p.y));
            gold = mix(gold,float3(0.97,0.25,0.27),mask(length(p-float2(0,0.066))-0.064,aa));
            cap = ornament(min(crown,gems),gold,aa,border);
        } else {
            float2 q = float2(abs(p.x),p.y+0.55);
            float arc = max(abs(length(q*float2(0.87,1))-0.752)-0.061,-q.y);
            float ear = roundRect(q-float2(0.82,0.027),float2(0.148,0.253),0.118);
            float3 blue = mix(float3(0.23,0.23,0.40),float3(0.47,0.48,0.82),mask(ear+0.04,aa));
            blue = mix(blue,float3(0.77,0.83,1),mask(length(q-float2(0.84,0.05))-0.066,aa));
            cap = ornament(min(arc,ear),blue,aa,border);
        }
        cap *= smoothstep(-0.04,0.06,anchor.z+0.65-depth);
        item = cap + item*(1.0-cap.a);
    }
    return item;
}

// 3D-wrapped stripes, depth-tested occlusion rim lines, curved skull eyes, layered shadow & FX.
kernel void compositeCat(texture2d<float, access::sample> field [[texture(0)]],
                         texture2d<float, access::write> out [[texture(1)]],
#if MIKAN_CUSTOM
                         texture2d<float, access::sample> atlas [[texture(2)]],
#endif
                         constant CatParams &c [[buffer(0)]],
                         uint2 id [[thread_position_in_grid]]) {
    uint W = out.get_width(), H = out.get_height();
    if (id.x >= W || id.y >= H) return;

    float span = c.view.y;
    float px = span / float(W);
    float aa = max(px * 0.85, 0.004);
    float2 uv = ((float2(id) + 0.5) / float(W) - 0.5) * float2(span, -span);

    // Bilinear sample the blurred 2D liquid SDF.
    constexpr sampler s(coord::normalized, filter::linear, address::clamp_to_edge);
    float2 texUV = (float2(id) + 0.5) / float2(W, H);
    float dBlur = field.sample(s, texUV).x;
    float4 friends = 0;
#if MIKAN_CUSTOM
    if (c.grid.x < 0.0) friends = workFriends(uv,c,aa,atlas);
#endif

    float outlineW = c.fx2.w;
    float stickerM = c.view.w > 0.5 ? mask(dBlur - outlineW, aa) : mask(dBlur, aa);
    float bodyM = mask(dBlur, aa);

    float4 result = float4(0.0);

    bool custom = MIKAN_CUSTOM && c.stripe2.w > 0.5;
    bool decorated = custom && (c.coatStyle.z > 0.5 || c.coatStyle.w > 0.5);
    // Fast path for empty background pixels: only shadow & FX.
    if (stickerM <= 0.001 && !decorated) {
        float sh = evalShadow(uv, c);
        result = sh * float4(0.14, 0.10, 0.13, 1.0);
        out.write(effects(uv,c,aa,result,0.0,dBlur,friends),id);
        return;
    }

    int surface = -1;
    float depth = -1e5;
    float3 coatColor = kSticker;

    if (bodyM > 0.001) {
        // Compute exact per-part minimum distance and front-most surface depth!
        float dPart[10];
        float zPart[10];
        float auxPart[10];
        for (int i = 0; i < 10; i++) { dPart[i] = 10.0; zPart[i] = -1e5; auxPart[i] = 0.0; }

        float2 plumeUV = 0.0;
        int capN = int(c.counts.x);
        for (int i = 0; i < capN; i++) {
            constant Cap2D &cap = c.caps[i];
            if (any(uv < cap.box.xy) || any(uv > cap.box.zw)) continue;
            int part = int(cap.meta.x);
            float3 dzu = capEval(uv, cap);
            if (dzu.x < dPart[part]) dPart[part] = dzu.x;
            if (part == 5 && c.tailInfo.w > 0 && dzu.x < 0.08) {
                float w = sq(0.08 - dzu.x);
                plumeUV += float2(dzu.z,1.0) * w;
            }
            if (dzu.y > zPart[part]) { zPart[part] = dzu.y; auxPart[part] = dzu.z; }
        }

        int ellN = int(c.counts.y);
        for (int i = 0; i < ellN; i++) {
            constant Ellip2D &el = c.ellips[i];
            if (any(uv < el.box.xy) || any(uv > el.box.zw)) continue;
            int part = int(el.c.w);
            float2 dz = ellipEval(uv, el);
            if (dz.x < dPart[part]) dPart[part] = dz.x;
            if (dz.y > zPart[part]) {
                zPart[part] = dz.y;
                if ((custom || c.tailInfo.w > 0 || (MIKAN_CUSTOM && c.traits.x == 13)) && part >= 1 && part <= 4) auxPart[part] = 1.0;
            }
        }

        // Winning front-most hard part, or nearest part inside melted liquid fillet bridges.
        int owner = -1;
        float bestZ = -1e4;
        for (int i = 0; i < 10; i++) {
            if (dPart[i] <= 0.002 && zPart[i] > bestZ) {
                bestZ = zPart[i];
                owner = i;
            }
        }
        bool inFillet = (owner < 0);
        if (inFillet) {
            float bestD = 10.0;
            for (int i = 0; i < 10; i++) {
                if (dPart[i] < bestD) { bestD = dPart[i]; owner = i; }
            }
            bestZ = zPart[owner];
        }

        float3 col = c.fur.rgb;
        surface = owner;
        depth = bestZ;
        float3 stripeCol = c.stripe.rgb;
        bool isBlackCat = c.eye.w > 0.5;

        // Clean flat tabby stripes & markings (skip noisy stripes on black cat).
        bool silver = c.tailInfo.w > 0;
        if (custom && silver && owner == 5 && plumeUV.y > 1e-5) auxPart[5] = plumeUV.x / plumeUV.y;
#if MIKAN_CUSTOM
        if (c.traits.x == 13) {
            col = lihuaCoat(owner,auxPart[owner],uv,bestZ,dPart[owner],aa,c);
        } else
#endif
        if (custom && c.coatStyle.x > 0.5) {
            if (!inFillet) {
                if (c.coatStyle.x > 4.5) col = silverCoat(owner,auxPart[owner],uv,bestZ,dPart[owner],aa,c);
                else col = customCoat(owner,auxPart[owner],uv,bestZ,aa,c);
            }
        } else if (!custom && (c.traits.x >= 6 || c.traits.x == 2)) {
            if (owner == 5 && plumeUV.y > 1e-5) auxPart[5] = plumeUV.x / plumeUV.y;
            col = markedCoat(owner,auxPart[owner],uv,bestZ,aa,c);
        } else if (!custom && silver) {
            if (owner == 5 && plumeUV.y > 1e-5) auxPart[5] = plumeUV.x / plumeUV.y;
            col = inFillet ? mix(c.fur.rgb,kPearl,0.54)
                           : silverCoat(owner,auxPart[owner],uv,bestZ,dPart[owner],aa,c);
        } else if (!inFillet && !isBlackCat) {
            if (owner == 0) {
                // Smooth body dorsal stripes directly from continuous capsule parameter `auxPart[0]`!
                float bodyU = auxPart[0];
                if (bodyU < 0.99) {
                    // Find interpolated spine center & tangent at `bodyU` for clean dorsal roll-off.
                    float segF = clamp(bodyU * 4.0, 0.0, 3.999);
                    int k = int(segF);
                    float hf = segF - float(k);
                    float3 pCenter = mix(c.spine[k].xyz, c.spine[k + 1].xyz, hf);
                    float3 sTan = normalize(c.spine[k + 1].xyz - c.spine[k].xyz + float3(0, 0, 1e-5));
                    float3 pSurf = float3(uv, bestZ);
                    float3 rad = pSurf - pCenter;
                    rad -= sTan * dot(rad, sTan);
                    float3 upP = c.backDir.xyz - sTan * dot(c.backDir.xyz, sTan);
                    float upLen = length(upP);
                    float rLen = length(rad);
                    float dorsum = (upLen > 1e-3 && rLen > 1e-3) ? dot(rad / rLen, upP / upLen) : 1.0;
                    // Fade out at rump hemisphere (bodyU near 0) and neck so there's no solid butt blotch!
                    float endFade = smoothstep(0.03, 0.10, bodyU) * smoothstep(0.99, 0.88, bodyU);
                    float dorsalGate = smoothstep(-0.06, 0.44, dorsum) * (1.0 - 0.45 * c.fx0.w);
                    float stripeD = 1.0;
                    float marks[5] = { 0.14, 0.34, 0.54, 0.74, 0.92 };
                    float widths[5] = { 0.036, 0.044, 0.044, 0.044, 0.036 };
                    for (int m = 0; m < 5; m++) {
                        float halfW = widths[m] * dorsalGate;
                        if (halfW > 0.004) {
                            stripeD = min(stripeD, abs(bodyU - marks[m]) - halfW);
                        }
                    }
                    float maskS = mask(stripeD, aa * 1.4) * smoothstep(-0.06, 0.16, dorsum) * endFade;
                    col = mix(col, stripeCol, maskS * 0.92);
                }
            } else if (owner >= 1 && owner <= 4) {
                // Two cute curved tabby bands cleanly wrapped along continuous leg `u`!
                float u = auxPart[owner];
                if (!custom && u > 0.86) {
                    float sock = smoothstep(0.88, 0.97, u);
                    col = mix(col, float3(1.0, 0.932, 0.805), 0.87 * sock);
                }
                if (u > 0.30 && u < 0.92) {
                    float dBand = min(abs(u - 0.52), abs(u - 0.76)) - 0.044;
                    float edgeFade = smoothstep(-0.01, 0.04, -dPart[owner]);
                    col = mix(col, stripeCol, mask(dBand, aa * 1.5) * edgeFade * 0.78);
                }
            } else if (owner == 5) {
                // Smooth continuous tail rings + cute dark tail tip.
                float f = auxPart[5];
                float ring = min(min(abs(f - 2.4), abs(f - 4.7)), min(abs(f - 7.0), abs(f - 9.2))) - 0.42;
                float tip = 10.6 - f;
                col = mix(col, stripeCol, mask(min(ring, tip), aa * 2.5));
            } else if (owner == 6) {
                // Forehead & cheek tabby stripes in exact skull-local 3D space!
                float3 h = toSkullLocal(uv, bestZ, c);
                float2 q = float2(abs(h.x), h.y);
                float muzzle = length((q - float2(0.086, -0.318)) / float2(0.233, 0.166)) - 1.0;
                float chin = mask(muzzle * 0.19, aa * 1.2) * smoothstep(0.27, 0.51, h.z);
                if (!custom) col = mix(col, float3(1.0, 0.938, 0.83), chin * 0.87);
                if (h.y > 0.28 && h.z > -0.15) {
                    float cBar = abs(q.x) - 0.053 * smoothstep(0.285, 0.46, q.y) * smoothstep(0.70, 0.58, q.y);
                    float sBar = abs(q.x - 0.205 - 0.21 * (q.y - 0.46)) - 0.045 * smoothstep(0.32, 0.45, q.y) * smoothstep(0.68, 0.57, q.y);
                    col = mix(col, stripeCol, mask(min(cBar, sBar), aa * 1.1));
                }
                if (q.x > 0.52 && h.y < 0.02 && h.y > -0.44) {
                    float w1 = line2(q, float2(0.56, -0.096), float2(0.81, -0.17)) - 0.024;
                    float w2 = line2(q, float2(0.535, -0.225), float2(0.764, -0.31)) - 0.022;
                    col = mix(col, stripeCol, mask(min(w1, w2), aa * 1.1));
                }
            }
        }
        if (custom && c.coatStyle.y > 0.5 && !inFillet) {
            // coatStyle.y 保留旧值 1 双白，2 仅白袜，3 仅白下巴。
            if (owner >= 1 && owner <= 4 && c.coatStyle.y < 2.5) col = mix(col,kPearl,smoothstep(0.81,0.91,auxPart[owner]));
            if (owner == 6 && c.coatStyle.y != 2.0) {
                float3 h = toSkullLocal(uv,bestZ,c);
                float muzzle = length((float2(abs(h.x),h.y)-float2(0.086,-0.318))/float2(0.25,0.18))-1.0;
                col = mix(col,kPearl,mask(muzzle*0.19,aa*1.2)*smoothstep(0.27,0.51,h.z));
            }
        }
        if (!inFillet && (owner == 7 || owner == 8)) {
            // Rotate the ear lining with the independent flick of each ear.
            float3 h = toSkullLocal(uv, bestZ, c);
            float s = owner == 7 ? 1.0 : -1.0;
            float tilt = c.earBase[owner - 7].w;
            float2 p = float2(s * h.x - 0.464, h.y - 0.31);
            float2 ear = float2(p.x*cos(tilt) - p.y*sin(tilt), p.x*sin(tilt) + p.y*cos(tilt));
            ear.y /= c.traits.y;
            if (silver) ear.y *= 1.126;
            float2 local = float2(ear.x + 0.022, ear.y - 0.246);
            float shape = max(abs(local.x) + local.y * 0.433 - 0.181,
                              max(0.028 + 0.40 * local.x * local.x - local.y, local.y - 0.408));
            float face = c.headFwd.z + 0.20 * s * c.headRight.z;
            float visible = smoothstep(0.03, 0.44, face) * smoothstep(-0.11, 0.014, h.z);
            float3 blush = isBlackCat ? float3(0.65,0.439,0.426) : float3(1.0,0.706,0.627);
            if (silver) {
                float lock = abs(local.y + local.x * 0.36 - 0.113);
                blush = mix(float3(0.921,0.668,0.66),kPearl,0.63*mask(lock-0.014,aa));
            }
            if (custom) blush = float3(c.mouthInfo.w,mix(c.fur.gb,float2(0.61,0.58),0.64));
            if (c.traits.x == 12) {
                float crease = abs(ear.y-0.366+0.59*ear.x+1.17*sq(ear.x));
                float shade = (1.0-smoothstep(0.275,0.458,ear.y))*0.54;
                col = mix(col,c.stripe.rgb,visible*(shade+0.46*mask(crease-0.016,aa)));
            } else {
                col = mix(col, blush, mask(shape, aa * 1.18) * visible * 0.94);
            }
        }

        if (owner == 0 && c.mood.z > 0.001) {
            // A warm oval follows the ventral surface, preserving the
            // darker flank and the original coat as the cat rolls back.
            float u = clamp(auxPart[0],0.0,1.0);
            float3 middle = mix(c.spine[0].xyz,c.spine[4].xyz,u);
            float underside = dot(middle-float3(uv,bestZ),c.backDir.xyz);
            float tummy = smoothstep(0.04,0.36,underside-0.88*sq(u-0.52));
            float3 soft = mix(kPearl,float3(1.0,0.877,0.819),0.45*tummy);
            col = mix(col,soft,0.96*tummy*c.mood.z);
        }
        if ((owner == 3 || owner == 4) && (c.headCenter.w > 0.35 || c.traits.z > 0.35)) {
            // The last four limb ellipsoids follow the two ears. Only the
            // upturned back paw exposes its pads during the side nap.
            float2 toe = c.ellips[15 + owner - 1].c.xy;
            float visible = max(smoothstep(0.38,0.89,c.headCenter.w),c.legOut[owner-1].w) *
                            smoothstep(0.28,0.72,toe.y - c.spine[0].y);
            float2 p = uv - toe;
            float2 up = mix(float2(0,1),c.legOut[owner-1].xy,c.traits.z);
            p = float2(p.x*up.y-p.y*up.x,dot(p,up));
            float pad = length(float2(p.x,(p.y+0.025)*1.17))-0.086;
            float toes = min(length(float2(abs(p.x)-0.083,p.y-0.065))-0.029,
                             length(p-float2(0,0.098))-0.034);
            col = mix(col,float3(0.90,0.567,0.568),visible*mask(min(pad,toes),aa));
        }

        // Only the open, raised paw shows its pads. They disappear as the
        // wrist rolls over for contact. No texture or separate sprite is needed.
        if ((owner == 1 || owner == 2) && c.fx1.z < 0.05) {
            float age = owner == 1 ? c.fxPos1.z : c.fxPos1.w;
            float amount = owner == 1 ? c.fx1.x : c.fx1.y;
            float visible = amount * (1.0 - smoothstep(-0.075, -0.026, age));
            visible = max(visible,max(c.mood.w,c.legOut[owner-1].w));
            if (visible > 0.01) {
                float2 hand = owner == 1 ? c.fxPos0.zw : c.fxPos1.xy;
                float2 q = uv - hand;
                float2 up = mix(float2(0,1),c.legOut[owner-1].xy,c.mood.z);
                q = float2(q.x*up.y-q.y*up.x,dot(q,up));
                float pad = length(float2(q.x, (q.y + 0.041)*1.18)) - 0.091;
                float beans = min(length(float2(abs(q.x)-0.10,q.y-0.072)),
                                  length(float2(q.x,q.y-0.127))) - 0.039;
                col = mix(col, float3(0.966,0.484,0.444), visible * mask(min(pad,beans), aa*0.85));
            }
        }

        // Paint curved 3D skull-mapped eyes & mouth strictly when the skull is in front!
        if (owner == 6) {
            float3 r = float3(c.headInv0.w, c.headInv1.w, c.headInv2.w);
            float3 h = toSkullLocal(uv, zPart[6], c);
            col = paintFace(col, h, r, aa, c);
            if (c.workPanel.x > 0.001) col = workVisor(col,h,r,c,aa);
        }

        // Crisp hand-inked self-occlusion rim lines where a front part overlaps another behind it!
        if (!inFillet) {
            float zBehind = -1e5;
            int behindPart = -1;
            for (int i = 0; i < 10; i++) {
                if (i == owner || dPart[i] > 0.03 || zPart[i] <= -1e4) continue;
                if (zPart[i] > zBehind) { zBehind = zPart[i]; behindPart = i; }
            }
            if (behindPart >= 0) {
                float gap = bestZ - zBehind;
                float edgeIn = -dPart[owner];
                float awayFromSticker = smoothstep(0.020, 0.080, -dBlur);
                float behindSoft = smoothstep(0.03, -0.04, dPart[behindPart]);
                float gapLo = (owner == 6 || owner == 5) ? 0.08 : 0.16;
                float gapHi = (owner == 6 || owner == 5) ? 0.26 : 0.36;
                float partGain = behindSoft;
                if (owner >= 1 && owner <= 4 && behindPart == 0) partGain *= (1.0 - 0.50 * c.tailInfo.z);
                if (owner == 6 && (behindPart == 7 || behindPart == 8)) partGain *= 0.65;
                if ((owner == 7 || owner == 8) && behindPart == 6) partGain *= 0.65;
                partGain *= (1.0 - 0.55 * c.fx0.w);
                if (silver) {
                    if (owner==9 || behindPart==9) partGain *= owner==6 ? 0.42 : 0.21;
                    if (owner >= 1 && owner <= 4 && behindPart == 0) partGain *= 0.6+0.4*c.mood.z;
                }
                float rimWidth = max(0.030, px * 1.15);
                float rimMask = mask(edgeIn - rimWidth, aa) * smoothstep(gapLo, gapHi, gap) * awayFromSticker * partGain;
                col = mix(col, c.rim.rgb, rimMask * 0.88);
            }
        }

        if (silver || c.traits.x >= 7) {
            // Warm ink at the inside edge keeps white fur legible on a white desktop.
            float ink = mask(-dBlur - max(0.021,px*0.9),aa);
            col = mix(col,c.rim.rgb,0.66*ink);
        }
        coatColor = mix(kSticker, col, bodyM);
    }

    float4 cat = float4(coatColor * stickerM, stickerM);
    if (decorated) {
        float4 gear = accessories(uv,depth,surface,aa,c);
        cat = gear + cat*(1.0-gear.a);
        stickerM = cat.a;
    }
    float sh = evalShadow(uv, c) * (1.0 - stickerM);
    result = cat + sh * float4(0.14, 0.10, 0.13, 1.0);
    out.write(effects(uv,c,aa,result,stickerM,dBlur,friends),id);
}
