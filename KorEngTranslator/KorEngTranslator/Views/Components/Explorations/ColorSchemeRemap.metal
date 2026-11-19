// Explorations branch: the COLOR SCHEME dropdown's recolor (ColorSchemeExploration.swift).
//
// The orbs and the glows draw in the app's warm palette: coral (hue ~8 degrees), orange, then
// amber and peach (~36-40 degrees). This carries each warm pixel along that run onto the chosen
// scheme's gradient (deep -> middle -> light), keeping the pixel's brightness (darker or lighter
// than the target color by the same amount) and its share of the palette's saturation, so pale
// glass stays pale and bright highlights stay bright. Whites, greys and cool colors pass through.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

[[ stitchable ]] half4 colorSchemeRemap(float2 position, half4 color, half4 deep, half4 middle, half4 light) {
    if (color.a < 0.002h) { return color; }

    // Un-premultiply
    float3 rgb = float3(color.rgb) / float(color.a);

    float maxC = max(rgb.r, max(rgb.g, rgb.b));
    float minC = min(rgb.r, min(rgb.g, rgb.b));
    float chroma = maxC - minC;
    float saturation = maxC > 0.0 ? chroma / maxC : 0.0;
    if (saturation < 0.02) { return color; }

    // HSV hue, in degrees, with the reds just below zero kept together (-60..300)
    float hue;
    if (maxC == rgb.r) {
        hue = (rgb.g - rgb.b) / chroma;
    } else if (maxC == rgb.g) {
        hue = (rgb.b - rgb.r) / chroma + 2.0;
    } else {
        hue = (rgb.r - rgb.g) / chroma + 4.0;
    }
    hue *= 60.0;
    if (hue > 300.0) { hue -= 360.0; }

    // Only the warm band moves: roses at about -40 degrees up to yellows at about 70
    float warm = smoothstep(-45.0, -20.0, hue) * (1.0 - smoothstep(55.0, 75.0, hue));
    float amount = warm * smoothstep(0.03, 0.16, saturation);
    if (amount <= 0.0) { return color; }

    // Where it sits on the palette run: coral 0, orange 0.5, amber / peach 1
    float t = clamp((hue - 6.0) / 32.0, 0.0, 1.0);
    float3 target = t < 0.5
        ? mix(float3(deep.rgb), float3(middle.rgb), t * 2.0)
        : mix(float3(middle.rgb), float3(light.rgb), (t - 0.5) * 2.0);

    // Same brightness as the source pixel: darken toward black, or lift toward white
    const float3 luma = float3(0.2126, 0.7152, 0.0722);
    float sourceLuma = dot(rgb, luma);
    float targetLuma = max(dot(target, luma), 0.001);
    float3 recolored = sourceLuma <= targetLuma
        ? target * (sourceLuma / targetLuma)
        : mix(target, float3(1.0), (sourceLuma - targetLuma) / max(1.0 - targetLuma, 0.001));

    // Same share of the palette's saturation (the palette itself sits around 0.6)
    float keep = clamp(saturation / 0.6, 0.0, 1.0);
    recolored = mix(float3(dot(recolored, luma)), recolored, keep);

    float3 result = mix(rgb, recolored, amount);
    return half4(half3(result) * color.a, color.a);
}
