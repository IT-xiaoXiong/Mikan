import Foundation
import simd

typealias V2 = SIMD2<Float>
typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>
let tau = Float.pi * 2
let canvasSpan: Float = 6.4
let cameraElevation: Float = 22.0 * .pi / 180.0
let floorProjection: Float = sin(cameraElevation)

func sat(_ x: Float) -> Float { min(1, max(0, x)) }
func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
func blend(_ a: V3, _ b: V3, _ t: Float) -> V3 { a + (b - a) * t }
func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = sat((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}
func wrap(_ x: Float) -> Float { atan2(sin(x), cos(x)) }
func damp(_ rate: Float, _ dt: Float) -> Float { 1 - exp(-rate * dt) }
func window(_ t: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
    smooth(a, b, t) * (1 - smooth(c, d, t))
}
