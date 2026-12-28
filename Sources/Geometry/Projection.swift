import simd
import Foundation

func rot(_ a: Float, _ axis: V3) -> simd_float3x3 {
    simd_float3x3(simd_quatf(angle: a, axis: axis))
}
let X = V3(1, 0, 0), Y = V3(0, 1, 0), Z = V3(0, 0, 1)

// Orthographic camera: 22 deg elevation, +u right, +v up, +w toward viewer.
let camSin = floorProjection
let camCos: Float = cos(cameraElevation)
private let camPivotY: Float = 1.18

func project3D(_ p: V3) -> V3 {
    let y = p.y - camPivotY
    return V3(p.x, y * camCos - p.z * camSin, y * camSin + p.z * camCos)
}

func unproject(_ point: V2, depthZ z: Float) -> V3 {
    V3(point.x, camPivotY + (point.y + z * camSin) / camCos, z)
}

func projectDir(_ d: V3) -> V3 {
    V3(d.x, d.y * camCos - d.z * camSin, d.y * camSin + d.z * camCos)
}

// Quadratic Bézier interpolation.
func qbez(_ a: V3, _ b: V3, _ c: V3, _ t: Float) -> V3 {
    let u = 1 - t
    return a * (u * u) + b * (2 * u * t) + c * (t * t)
}
