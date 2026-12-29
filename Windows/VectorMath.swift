// The Swift standard library has SIMD vectors on WASI. Supply only the
// functions and column-major 3x3 operations used by Core and Geometry.
import WASILibc

func abs(_ a: V2) -> V2 { V2(abs(a.x),abs(a.y)) }
func simd_dot(_ a: V2, _ b: V2) -> Float { a.x*b.x + a.y*b.y }
func simd_dot(_ a: V3, _ b: V3) -> Float { a.x*b.x + a.y*b.y + a.z*b.z }
func simd_length(_ v: V2) -> Float { simd_dot(v,v).squareRoot() }
func simd_length(_ v: V3) -> Float { simd_dot(v,v).squareRoot() }
func simd_distance(_ a: V2, _ b: V2) -> Float { simd_length(a-b) }
func simd_distance(_ a: V3, _ b: V3) -> Float { simd_length(a-b) }
func simd_normalize(_ v: V3) -> V3 { v / simd_length(v) }
func simd_min(_ a: V2, _ b: V2) -> V2 { V2(min(a.x,b.x),min(a.y,b.y)) }
func simd_max(_ a: V2, _ b: V2) -> V2 { V2(max(a.x,b.x),max(a.y,b.y)) }
func simd_clamp(_ v: V2, _ l: V2, _ h: V2) -> V2 {
    simd_min(h,simd_max(v,l))
}
func simd_cross(_ a: V3, _ b: V3) -> V3 {
    V3(a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x)
}

struct simd_quatf {
    let angle: Float
    let axis: V3
}

struct simd_float3x3 {
    let a, b, c: V3
    init(_ a: V3, _ b: V3, _ c: V3) { self.a = a; self.b = b; self.c = c }

    init(_ rotation: simd_quatf) {
        let v = rotation.axis, s = sinf(rotation.angle), t = cosf(rotation.angle)
        func turn(_ x: V3) -> V3 {
            x*t + simd_cross(v,x)*s + v*((1-t)*simd_dot(v,x))
        }
        self.init(turn(X),turn(Y),turn(Z))
    }
    subscript(i: Int) -> V3 { i == 0 ? a : i == 1 ? b : c }
    static func * (m: Self, v: V3) -> V3 { m.a*v.x + m.b*v.y + m.c*v.z }
    static func * (m: Self, n: Self) -> Self { Self(m*n.a, m*n.b, m*n.c) }
    var transpose: Self { Self(V3(a.x,b.x,c.x),V3(a.y,b.y,c.y),V3(a.z,b.z,c.z)) }
    var inverse: Self {
        let d = simd_cross(b,c)
        let det = simd_dot(a,d)
        return Self(d/det,simd_cross(c,a)/det,simd_cross(a,b)/det).transpose
    }
}
