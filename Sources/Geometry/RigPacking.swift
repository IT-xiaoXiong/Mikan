import Foundation
import simd

extension Rig {
    private func worldVec(_ v: V3) -> V3 {
        transform * V3(v.x * squashVec.x, v.y * squashVec.y, v.z * squashVec.z)
    }

    private func worldDir(_ d: V3) -> V3 {
        let w = transform * d
        return w / max(1e-5, simd_length(w))
    }

    // Build exact 2D conic matrix of a 3D ellipsoid with world center `cw` and
    // world-space orthonormal axes (ax, ay, az) with radii (rx, ry, rz).
    private static func appendEllip2D(_ result: inout [V4], _ cw: V3, _ ax: V3, _ ay: V3, _ az: V3,
                                    _ r: V3, _ partID: Float) {
        let p = project3D(cw)
        let ex = projectDir(ax), ey = projectDir(ay), ez = projectDir(az)
        let rx2 = r.x * r.x, ry2 = r.y * r.y, rz2 = r.z * r.z
        // Covariance M = ex*ex^T*rx2 + ey*ey^T*ry2 + ez*ez^T*rz2 in camera (u, v, w) coords.
        let m00 = ex.x * ex.x * rx2 + ey.x * ey.x * ry2 + ez.x * ez.x * rz2
        let m01 = ex.x * ex.y * rx2 + ey.x * ey.y * ry2 + ez.x * ez.y * rz2
        let m02 = ex.x * ex.z * rx2 + ey.x * ey.z * ry2 + ez.x * ez.z * rz2
        let m11 = ex.y * ex.y * rx2 + ey.y * ey.y * ry2 + ez.y * ez.y * rz2
        let m12 = ex.y * ex.z * rx2 + ey.y * ey.z * ry2 + ez.y * ez.z * rz2
        let m22 = ex.z * ex.z * rx2 + ey.z * ey.z * ry2 + ez.z * ez.z * rz2
        // Invert 2x2 upper-left block A.
        let det = max(1e-8, m00 * m11 - m01 * m01)
        let invDet = 1.0 / det
        let qxx = m11 * invDet
        let qxy = -m01 * invDet
        let qyy = m00 * invDet
        // w = A^-1 * b, s = m22 - b^T * w.
        let wx = qxx * m02 + qxy * m12
        let wy = qxy * m02 + qyy * m12
        let sDepth = max(1e-6, m22 - (m02 * wx + m12 * wy))
        // Bounding half-extents of projected ellipse are sqrt(m00), sqrt(m11).
        let hx = sqrt(max(1e-6, m00))
        let hy = sqrt(max(1e-6, m11))
        // Minimum semi-axis for safe interior distance fallback.
        let trace = m00 + m11
        let disc = sqrt(max(0, (m00 - m11) * (m00 - m11) + 4 * m01 * m01))
        let minR = sqrt(max(1e-6, 0.5 * (trace - disc)))
        let maxR = sqrt(max(1e-6, 0.5 * (trace + disc)))
        result.append(V4(p.x, p.y, p.z, partID))
        result.append(V4(qxx, qxy, qyy, sDepth))
        result.append(V4(wx, wy, minR, maxR))
        result.append(V4(p.x - hx - 0.55, p.y - hy - 0.55, p.x + hx + 0.55, p.y + hy + 0.55))
    }

    private static func appendCap2D(_ result: inout [V4], _ aw: V3, _ ra: Float, _ bw: V3, _ rb: Float,
                                  _ partID: Float, _ u0: Float = 0, _ u1: Float = 1) {
        let a = project3D(aw), b = project3D(bw)
        let rMax = max(ra, rb) + 0.55
        result.append(V4(a.x, a.y, b.x, b.y))
        result.append(V4(ra, rb, a.z, b.z))
        result.append(V4(partID, u0, u1, 0))
        result.append(V4(min(a.x, b.x) - rMax, min(a.y, b.y) - rMax, max(a.x, b.x) + rMax, max(a.y, b.y) + rMax))
    }

    // The silver cat's cheek tufts rotate with her skull. Her bib follows
    // the shoulders, so it stays behind her chin when she looks around.
    private func addLongHair(_ caps: inout [V4], _ ellips: inout [V4], amount: Float) {
        let fade = amount * (1 - 0.47 * pose.sleep)
        let base = blend(chest,head,0.135) + V3(0,-0.065,0.138 + 0.08 * pose.sit)
        let bib = V3(0.798,0.59,0.565) * (0.87 + 0.13 * fade)
        Self.appendEllip2D(&ellips, worldPt(base),worldVec(X),worldVec(Y),worldVec(Z),bib,9)
        func tuft(_ from: V3, _ to: V3, _ radius: Float, _ tag: Float = 0) {
            Self.appendCap2D(&caps, worldPt(from),radius * amount,worldPt(to),0.066,9,tag,tag+1)
        }
        let drift = 0.044 * sin(pose.phase * tau) * pose.walk + 0.035 * pose.turn
        for s: Float in [1,-1] {
            func cheek(_ a: V3, _ b: V3) {
                let root = head + headBasis * a
                let tip = head + headBasis * b
                tuft(root,blend(root,tip,amount),0.212,2)
            }
            cheek(V3(s * 0.618,0.065,0.053),V3(s * 0.908,-0.034,-0.076))
            cheek(V3(s * 0.626,-0.11,0.096),V3(s * 0.97,-0.266,0.024))
            cheek(V3(s * 0.496,-0.262,0.135),V3(s * 0.825,-0.504,0.115))
            tuft(base + V3(s * 0.49,0.098,0.04),
                 base + V3(s * 0.851 + drift,(-0.196 - 0.035 * s) * fade,0.15),0.291)
            tuft(base + V3(s * 0.33,-0.145,0.225),
                 base + V3(s * 0.653 + drift,(-0.431 + 0.027 * s) * fade,0.245),0.289)
            tuft(base + V3(s * 0.133,-0.183,0.325),
                 base + V3(s * 0.359 + drift,(-0.546 - 0.021 * s) * fade,0.312),0.298)
        }
        tuft(base + V3(0,-0.24,0.346),base + V3(drift - 0.065,-0.631 * fade,0.365),0.277)

        // Tufts lie along the tail at the same joints as the silver gradient.
        for k in [4,7,9] {
            let a = tail[k], b = tail[k + 2]
            let flank = worldVec(V3(k == 7 ? -1 : 1,0.26,0.24))
            let start = worldPt(V3(a.x,a.y,a.z)) + flank * 0.117
            let end = worldPt(V3(b.x,b.y,b.z)) + flank * (b.w + 0.048)
            Self.appendCap2D(&caps, start,0.187 * amount,end,0.031,5,Float(k),Float(k + 2))
        }
    }

    // Packed buffer matching CatParams in Resources/Mikan.metal.
    static let capsuleCapacity = 56
    static let ellipsoidCapacity = 20
    static let headerCount = 58 + KeyBubble.capacity + 6
    static let primitiveStride = 4
    static let uniformCount = headerCount + primitiveStride * (capsuleCapacity + ellipsoidCapacity)
    static let uniformBytes = uniformCount * MemoryLayout<V4>.stride

    func pack(_ o: Options, pixels: Float, span: Float = canvasSpan, fieldRes: Float = 192) -> [V4] {
        let pal = appearance.palette
        let profile = appearance.anatomy
        let skull = profile.skull
        let fluff: Float = profile.mane * (1 - 0.55 * pose.tuck)
        let act = pose.activity.performance
        let legMelt: Float = lerp(0.128, 0.28, loaf) * (1 - 0.5 * abs(pose.fall)) * (1 - 0.67 * sprawl)
                           * (1 - 0.48*act.prowl) * (1 - 0.49*max(act.repose.sploot,act.repose.lounge,act.repose.tuck))
        let earMelt: Float = 0.10
        let outlineW: Float = o.outline ? 0.125 : 0.0

        // World basis for skull.
        let hx = worldVec(headBasis[0])
        let hy = worldVec(headBasis[1])
        let hz = worldVec(headBasis[2])
        let headW = worldPt(head)
        let headP = project3D(headW)
        // Inverse mapping: camera-space delta -> un-squashed skull local coords.
        let camM = simd_float3x3(projectDir(hx), projectDir(hy), projectDir(hz))
        let camInv = camM.inverse
        let headFwd = simd_normalize(projectDir(hz))
        let headUp = simd_normalize(projectDir(hy))
        let headRight = simd_normalize(projectDir(hx))

        // The auricle fans outward from a wide root, tapering to a soft point.
        // Write the skull, ears, feet and optional bib directly in shader order.
        let ellipLimit = Self.primitiveStride * Self.ellipsoidCapacity
        var ellips = [V4]()
        ellips.reserveCapacity(ellipLimit)
        Self.appendEllip2D(&ellips, headW, hx, hy, hz, skull, 6)
        let scratchingUp = pose.wheelPaw.direction == .up ? pose.wheelPaw.slope : 0
        var earTips = [V2]()
        var earBases = [V4]()
        let earN = 7
        for s: Float in [1, -1] {
            let splay = 0.29 + 0.61*pose.activity.puff + (s > 0 ? earTwitch : -0.5 * earTwitch) + 0.19 * pose.sleep
                + 0.08 * pose.run * pose.walk - 0.06 * pose.attention + 0.10 * pose.pawPress + 0.106 * fluff
                + 0.51 * pose.flinch + 0.23*act.pet + (s == pose.activity.side ? 0.41*act.scratch : 0)
                + s*pose.activity.side*0.15*act.rollChest + act.sulk*(0.63+s*0.095)
                + act.regret*(0.58-0.086*s) - 0.09*act.prowl + 0.232*scratchingUp
                + act.repose.listen*(0.55+s*pose.activity.side*0.136*act.repose.glance)
                + (s == pose.touchedEar.x ? 0.24*pose.touchedEar.y : 0)
                + (s > 0 ? pose.expression.ear.x : pose.expression.ear.y)
            let leanFwd = 0.025 + 0.17*act.prowl - 0.21*act.regret - 0.30*act.sulk - 0.26*act.repose.listen - 0.38*pose.activity.puff - 0.34 * pose.run * pose.walk + 0.16 * pose.attention
            // 贴刘海的一只耳朵向头顶收，避免歪头时耳根被切掉。
            let baseLocal = V3(s * (s == -pose.peekSide ? 0.27 : 0.464 + 0.029*profile.fold), 0.31 + 0.065*profile.fold, 0.0)
            let baseW = headW + hx * baseLocal.x + hy * baseLocal.y + hz * baseLocal.z
            earBases.append(V4(project3D(baseW), splay))
            let earTilt = rot(-s * splay, Z) * rot(leanFwd, X) * rot(s * 0.20, Y)
            let ex = worldVec(headBasis * earTilt[0])
            let ey = worldVec(headBasis * earTilt[1])
            let ez = worldVec(headBasis * earTilt[2])
            let earH: Float = (0.765 - 0.102 * fluff) * profile.ears
            var tipP = V2.zero
            for k in 0..<earN {
                let f = Float(k) / Float(earN - 1)
                let v = f * (1.32 - 0.32 * f)
                let fold = profile.fold * smooth(0.35,1,v)
                let h = earH * v - 0.496*fold
                let centerLocal = baseLocal + earTilt * V3(s*0.092*fold,h,0.537*fold)
                let cw = headW + hx * centerLocal.x + hy * centerLocal.y + hz * centerLocal.z
                let hw = lerp(0.391, 0.054 + 0.022 * fluff + 0.061*fold, v)
                let hh = lerp(0.208, 0.071, v)
                let th = lerp(0.279, 0.070, v)
                let partID: Float = s > 0 ? 7 : 8
                Self.appendEllip2D(&ellips, cw, ex, ey, ez, V3(hw, hh, th), partID)
                if k == earN - 1 {
                    let tp = project3D(cw + ey * (hh * 0.45))
                    tipP = V2(tp.x, tp.y)
                }
            }
            earTips.append(tipP)
        }

        // Capsules: 7 body + 20 legs + 12 tail = 39 capsules.
        let capLimit = Self.primitiveStride * Self.capsuleCapacity
        var caps = [V4]()
        caps.reserveCapacity(capLimit)
        let rPelvis = lerp(0.545, 0.716, loaf) + 0.105 * fluff - 0.138 * sprawl
        let rMid = 0.079*pose.activity.puff + lerp(0.441, 0.664, loaf) - 0.083 * pose.sleep + 0.096 * fluff - 0.081 * sprawl + 0.095*act.rollHip - 0.052*act.prowl
        let rChest = lerp(0.528, 0.61, loaf) + 0.086 * fluff - 0.051 * sprawl - 0.044*act.prowl
        let rNeck = lerp(0.426, 0.495, loaf) + 0.103 * fluff

        // Body spine quadratic curve (4 segments: pelvis -> mid -> chest).
        var spinePts = [V4]()
        var spineWorld = [V3]()
        for k in 0...4 {
            let u = Float(k) / 4.0
            let pw = worldPt(qbez(hip, midCtl, chest, u))
            let r = ((1 - u) * (1 - u) * rPelvis + 2 * u * (1 - u) * rMid + u * u * rChest) * profile.width
            spineWorld.append(pw)
            let spread = (pose.expression.melt*0.062+pose.expression.rest.sink*0.047)*(1-abs(u*2-1))
            spinePts.append(V4(project3D(pw), r+spread))
        }
        for k in 0..<4 {
            let u0 = Float(k) / 4.0
            let u1 = Float(k + 1) / 4.0
            Self.appendCap2D(&caps, spineWorld[k], spinePts[k].w, spineWorld[k + 1], spinePts[k + 1].w, 0, u0, u1)
        }
        // Neck bridge (3 segments: chest -> head, wide & plump so zero skinny gap!).
        var prevN = worldPt(chest)
        var prevR = rChest
        var prevNU: Float = 1.15
        for k in 1...3 {
            let u = Float(k) / 3.0
            let pw = worldPt(qbez(chest, neckCtl, head, u))
            let r = lerp(rChest, rNeck, sqrt(u))
            let nextNU = 1.15 + u * 0.5
            Self.appendCap2D(&caps, prevN, prevR, pw, r, 0, prevNU, nextNU)
            prevN = pw
            prevR = r
            prevNU = nextNU
        }

        // Legs (4 × 5 = 20 capsules) + 4 rounded foot ellipsoids.
        var legOuts = [V4]()
        for (idx, l) in limbs.enumerated() {
            let partID = Float(idx + 1)
            let attach = l.front ? chest : hip
            let start = Limb.start(l.socket,on:attach)
            let ctrl = l.bend * 1.65 - (start + l.ankle) * 0.325
            let lifted = !l.front && l.side != pose.tailSide ? sprawl : 0
            let turned = l.front ? act.rollChest : act.rollHip
            // A little more forearm above the Li Hua wrist. Keep the pads
            // and ankle contact points fixed for typing, walking and batting.
            let forearm: Float = l.front ? appearance.forearmBoost : 0
            let r0 = (l.front ? 0.278 + forearm : lerp(0.318, 0.445, loaf)) + fluff * 0.043 - 0.115 * lifted - 0.028*turned
            let r1 = (l.front ? 0.229 + forearm*0.74 : lerp(0.265, 0.36, loaf)) + fluff * 0.028 - 0.201 * lifted - 0.047*turned
            let typing = l.front ? pose.activity.keyboard.reveal : 0
            let stretch: Float = l.front ? pose.wheelPaw.slope : 0
            let r2: Float = 0.193 - 0.043 * lifted - 0.042*typing - 0.016*stretch
            var prevP = worldPt(start)
            var prevLR = r0
            var prevU: Float = 0
            for k in 1...5 {
                let u = Float(k) / 5.0
                let pw = worldPt(qbez(start, ctrl, l.ankle, u))
                let r = (1 - u) * (1 - u) * r0 + 2 * u * (1 - u) * r1 + u * u * r2
                Self.appendCap2D(&caps, prevP, prevLR, pw, r, partID, prevU, u)
                prevP = pw
                prevLR = r
                prevU = u
            }
            let fDir = worldDir(l.footDir)
            // The little pads turn with a raised paw and disappear when it
            // takes weight. Keep the existing four vectors in both shaders.
            let padUp = simd_normalize(V3(0.68*fDir.x,0.78,0))
            let rolled = smooth(0.48,0.93,turned) * smooth(0.40,0.68,l.toe.y)
            let curled = l.side == pose.activity.side ? (l.front ? 0.78*act.pullPaws.x : 0.52*act.pullPaws.y) : 0
            let paw = pose.wheelPaw.amount(idx)
            let beans = paw * pose.wheelPaw.lift * smooth(0.15,0.70,fDir.y) * (1-pose.wheelPaw.slope)
            let show = max(rolled,curled,beans)
            legOuts.append(V4(padUp,show))
            let fRight = simd_normalize(simd_cross(Y, fDir))
            let fUp = simd_normalize(simd_cross(fDir, fRight))
            let press = idx == 0 ? pose.pawPress * pose.left : idx == 1 ? pose.pawPress * pose.right : 0
            let flat = max(press,0.62*paw*pose.wheelPaw.plant)
            let radii = V3(0.215 + 0.022 * fluff + 0.049 * flat - 0.044*typing + 0.038*stretch,
                           0.185 - 0.028 * flat, 0.275 + 0.060 * flat - 0.027*typing)
            Self.appendEllip2D(&ellips, worldPt(l.toe), fRight, fUp, fDir, radii, partID)
        }

        // Tail (12 capsules).
        let tailTip2D = projectedTailTip()
        for k in 0..<12 {
            let a = tail[k], b = tail[k + 1]
            let aw = worldPt(V3(a.x, a.y, a.z))
            let bw = worldPt(V3(b.x, b.y, b.z))
            Self.appendCap2D(&caps, aw, a.w, bw, b.w, 5, Float(k), Float(k + 1))
        }
        if longHair { addLongHair(&caps, &ellips, amount:fluff) }
        if pose.activity.puff > 0.001 {
            let r = pose.activity.puff
            let ridge = qbez(hip,midCtl,chest,0.47)
            let tip = ridge + V3(0,r*(0.74 + 0.085*fluff),-0.31*r)
            Self.appendCap2D(&caps, worldPt(ridge),0.28*r,worldPt(tip),0.026,0,0.47,0.41)
        }
        let capCount = Float(caps.count / Self.primitiveStride)
        let ellipCount = Float(ellips.count / Self.primitiveStride)
        precondition(caps.count <= capLimit && ellips.count <= ellipLimit, "CatParams capacity exceeded")
        caps += repeatElement(V4.zero, count: capLimit - caps.count)
        ellips += repeatElement(V4.zero, count: ellipLimit - ellips.count)

        // Ground shadow blobs (up to 8 flattened floor ellipses).
        let shadowAlpha = (1-0.94*pose.wheelPaw.slope) * (1.0 - 0.52 * pose.hop) * 0.16 * (1-0.72*act.leap) * (1-act.perch)
        var shadows = [V4]()
        var sAlphas = [Float](repeating: 0, count: 8)
        let bodyCenterW = worldPt((hip + chest) * 0.5)
        let hipW = worldPt(hip), chestW = worldPt(chest)
        let groundBlobs: [(V3, Float, Float, Float)] = [
            (bodyCenterW, 0.92 + 0.15 * abs(transform[2].x), 0.52 + 0.12 * abs(transform[2].z), 1.0),
            (hipW, 0.68, 0.50, 0.72),
            (chestW, 0.66, 0.50, 0.72),
            (worldPt(limbs[0].toe), 0.25, 0.20, sat(1.4 - worldPt(limbs[0].toe).y * 2.0)),
            (worldPt(limbs[1].toe), 0.25, 0.20, sat(1.4 - worldPt(limbs[1].toe).y * 2.0)),
            (worldPt(limbs[2].toe), 0.26, 0.21, sat(1.4 - worldPt(limbs[2].toe).y * 2.0)),
            (worldPt(limbs[3].toe), 0.26, 0.21, sat(1.4 - worldPt(limbs[3].toe).y * 2.0)),
            (headW, 0.72, 0.55, 0.35 * (1 - loaf * 0.2))
        ]
        for (i, b) in groundBlobs.enumerated() {
            let gp = project3D(V3(b.0.x, 0, b.0.z))
            var pos = V2(gp.x,gp.y), opacity = b.3
            if i >= 3 && i < 7 && pose.feet.count == 4 {
                let leg = i - 3
                let foot = pose.feet[leg]
                let active = leg == 0 ? pose.left : leg == 1 ? pose.right : 0
                let repose = act.repose
                let resting = leg < 2 ? max(repose.sploot,repose.lounge) : max(repose.stretch,repose.flank)
                let w = pose.plantWeight * (1 - max(active,pose.wheelPaw.amount(leg),repose.tuck,resting))
                pos += (foot.offset + V2(pose.framingX,-0.17*camCos) - pos) * w
                opacity = lerp(opacity,1-smooth(0.01,0.30,foot.lift),w)
            }
            shadows.append(V4(pos.x, pos.y, b.1, b.2 * camSin + 0.08))
            sAlphas[i] = shadowAlpha * opacity
        }

        let pawLP = projectedToe(0)
        let pawRP = projectedToe(1)
        // 扒边爪保持掌心朝外，复用落爪前的肉垫绘制，不触发落点火花。
        let hook = pose.peekSide * sat(pose.peekTilt/0.32)
        let leftAge = hook > 0 ? 0 : pose.leftAge
        let rightAge = hook < 0 ? 0 : pose.rightAge
        let backP = simd_normalize(projectDir(worldDir(backDir)))

        var header: [V4] = [
            V4(pixels, span, pose.time, o.outline ? 1 : 0),                 // 0: view
            V4(capCount, ellipCount, fieldRes, Float(appearance.rigCoat.rawValue)),                       // 1: counts
            V4(pal.fur, blink),                                             // 2: fur
            V4(pal.stripe, earMelt),                                        // 3: stripe
            V4(pal.rim, legMelt),                                           // 4: rim
            V4(pal.eye, pal.hollowEye),                                     // 5: eye
            V4(pal.pupil, pose.look),                                       // 6: pupil
            V4(pal.lid, -pose.attention * 0.67 - pose.pawPress * 0.58 - pose.activity.keyboard.reveal * 0.6 + pose.activity.peek * 0.72 + act.beg*0.85 + pose.interest*0.5),
            V4(pose.sleep, pose.dazed, pose.fall, pose.tuck),               // 8: fx0
            V4(max(pose.left,hook), max(pose.right,-hook), pose.hop, pose.grip), // 9: fx1
            V4(max(pose.happy,pose.activity.rub,act.content), max(pose.mouthOpen,pose.activity.lick,pose.activity.call,pose.activity.chew*0.63,act.sneeze,1.7*act.yawnGap), pose.stretch, outlineW),
            V4(earTips[0].x, earTips[0].y, earTips[1].x, earTips[1].y),     // 11: earTips
            V4(headP, sprawl),                                              // 12: headCenter
            V4(camInv[0], skull.x),                               // 13: headInv0
            V4(camInv[1], skull.y),                               // 14: headInv1
            V4(camInv[2], skull.z),                               // 15: headInv2
            V4(headFwd, pose.activity.call),                                                 // 16: headFwd
            V4(headUp, pose.activity.chew),                                                  // 17: headUp
            V4(headRight, pose.activity.peek),                                               // 18: headRight
            V4(backP, pose.activity.bat),                                                   // 19: backDir
            V4(headP.x, headP.y, pawLP.x, pawLP.y),                         // 20: fxPos0
            V4(pawRP.x, pawRP.y, leftAge - PawBeat.contact, rightAge - PawBeat.contact) // 21: fxPos1
        ]
        header.reserveCapacity(Self.uniformCount)
        header += spinePts                                                  // 22..26
        header += legOuts                                                   // 27..30
        header += shadows                                                   // 31..38
        header.append(V4(sAlphas[0], sAlphas[1], sAlphas[2], sAlphas[3]))   // 39
        header.append(V4(sAlphas[4], sAlphas[5], sAlphas[6], sAlphas[7]))   // 40
        header.append(V4(tailTip2D.x, tailTip2D.y, loaf, fluff))                // 41: tailInfo
        header.append(earBases[0])                                   // 42: earLBase
        header.append(earBases[1])                                   // 43: earRBase
        // Recipes use their own accessories. Slot 44.w carries the ear tint in that shader.
        header.append(V4(pal.mouth,!appearance.material.custom ? Float(o.decoration.rawValue) : pal.innerEar.x))
        let pad = pose.activity.keyboard
        header.append(V4(pad.reveal,pad.light.x,pad.light.y,pose.opacity))
        // Slot 46 is a union. A keyboard always has positive pitch.
        // Only an Agent performance without keys can use a negative sprite tag.
        let scene = pad.reveal > 0 ? nil : pose.activity.workmates
        header.append(scene?.packed ?? KeyLayout.grid)
        header += KeyLayout.runs
        header.append(V4(pad.targets[0].x,pad.targets[0].y,pad.targets[1].x,pad.targets[1].y))
        for bubble in pad.bubbles { header.append(bubble.packed) }
        header += repeatElement(V4.zero,count:KeyBubble.capacity - pad.bubbles.count)
        let excitement = max(pose.activity.puff,act.focused,pose.interest,pose.flinch,0.78*pose.walk*pose.run)
        header.append(V4(excitement,act.tongue,act.rollChest,act.beg))
        header.append(act.external ? .zero : act.ball)
        header.append(V4(act.external ? 0 : act.box,act.hiss-act.sulk,act.peek,act.perch))
        header.append(V4(Float(profile.pattern.rawValue),profile.ears,act.rollHip,o.habits.bubbles == .hearts ? 1 : 0))
        header.append(pose.visibleClearance)
        // 顶部 UV 以有效体型为单位。补偿宿主将画布边长取整到整点的误差。
        let side = (pose.renderSize > 0 ? pose.renderSize : o.size) / 3.55 * span
        header.append(pose.notchClip * (side / max(1,side.rounded())))    // 62: notchClip
        switch appearance.material {
        case let .recipe(pattern,socks,chin,hat,neck,stripe2,eye2):
            // 保留旧值 1 表示双白，2 仅白袜，3 仅白下巴。
            let white: Float = socks ? (chin ? 1 : 2) : (chin ? 3 : 0)
            header.append(V4(Float(pattern.rawValue),white,Float(hat.rawValue),Float(neck.rawValue)))
            header.append(V4(stripe2,1))
            header.append(V4(project3D(chestW),atan2(-headUp.x,headUp.y)))
            header.append(eye2.map { V4($0,1) } ?? .zero)
        case .legacy:
            header += [V4.zero,.zero,.zero,.zero]
        }
        let panel = pose.activity.workPanel
        header.append(V4(panel.reveal,panel.phase,panel.focus.x,panel.focus.y)) // 67: workPanel
        let face = pose.expression
        header.append(V4(face.eye.x,face.eye.y,face.peek,Float(pose.activity.workingMask))) // 68: live expression
        precondition(header.count == Self.headerCount, "CatParams header size mismatch")
        header += caps
        header += ellips
        return header
    }

    // Backwards-compatible accessor for existing tests that sanity-check finiteness.
    func uniforms(_ o: Options, pixels: Float, span: Float = canvasSpan) -> [V4] {
        pack(o, pixels: pixels, span: span)
    }
}
