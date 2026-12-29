import AppKit
import QuartzCore

// Short, locally synthesized foley. No audio session or player is started until a sound is requested.
final class Foley {
    private var cache = [Cue:NSSound]()
    private var last: CFTimeInterval = -1

    func play(_ cue: Cue, _ volume: Float) {
        let now=CACurrentMediaTime()
        guard now-last >= 0.105 else { return }
        last=now
        if cache[cue] == nil { cache[cue] = NSSound(data: Self.wave(cue)) }
        if let sound=cache[cue] {
            if sound.isPlaying { sound.stop() }
            sound.volume=volume
            sound.play()
        }
    }
    func stop() { cache.values.forEach { $0.stop() } }

    static func wave(_ cue: Cue) -> Data {
        let duration: Float
        switch cue {
        case .pat: duration=0.088
        case .hop: duration=0.172
        case .rumble: duration=0.293
        case .dazed: duration=0.47
        case .wake: duration=0.36
        case .yowl: duration=1.46
        case .munch: duration=0.16
        case .scratch: duration=0.20
        case .chirp: duration=0.19
        }
        let rate = 24000, count=Int(Float(rate)*duration)
        var data=Data()
        func text(_ s: String) { data.append(contentsOf:s.utf8) }
        func append<T: FixedWidthInteger>(_ n:T) {
            var v=n.littleEndian
            withUnsafeBytes(of:&v) { data.append(contentsOf:$0) }
        }
        text("RIFF"); append(UInt32(36+count*2)); text("WAVEfmt ")
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate*2)); append(UInt16(2)); append(UInt16(16))
        text("data"); append(UInt32(count*2))
        var phase: Float=0, noise: Float=0, crisp: Float=0
        var seed: UInt32=3128
        for i in 0..<count {
            let u=Float(i)/Float(count)
            seed = 1664525 &* seed &+ 1013904223
            noise += 0.24*(Float(seed)/2147483648-1-noise)
            let f:Float
            switch cue {
            case .yowl:
                let v = u < 0.57 ? u / 0.57 : (u - 0.57) / 0.43
                f = 282 + 191*sin(min(1,v*1.19)*Float.pi) - 68*v + 9*sin(39*v) + (u < 0.57 ? 0 : 28)
            case .pat: f=215+395*exp(-13*u)
            case .hop: f=307+428*sin(2.56*u)
            case .rumble: f=91+18*sin(27*u)
            case .dazed: f=542+86*sin(17*u)-304*u
            case .wake: f=382+236*sin(4.35*u)+11*sin(38*u)
            case .munch:
                // 两个低通的差值保留中高频，两次短促脉冲模拟咬碎干粮。
                crisp += 0.78*(Float(seed)/2147483648-1-crisp)
                let crunch = window(u,0,0.025,0.06,0.42) + 0.68*window(u,0.31,0.35,0.42,1)
                append(Int16((crisp-noise)*crunch*21000))
                continue
            case .scratch:
                let sweep = window(u,0,0.11,0.19,0.54) + 0.76*window(u,0.43,0.58,0.69,1)
                append(Int16(noise*sweep*18400))
                continue
            case .chirp:
                let v = (2*u).truncatingRemainder(dividingBy:1)
                f = 2200 + 1100*smooth(0,0.4,v) - 700*smooth(0.4,0.92,v)
                phase += tau*f/Float(rate)
                append(Int16(sin(phase)*window(v,0,0.1,0.42,0.92)*6800))
                continue
            }
            phase += tau*f/Float(rate)
            var env = min(1,u*32)*pow(1-u,1.36)
            var sample = 0.55*sin(phase)+0.14*sin(2*phase)+0.23*noise
            if cue == .yowl {
                let v = u < 0.57 ? u / 0.57 : (u - 0.57) / 0.43
                let oo = smooth(0.23,0.65,v)
                let rasp = 0.83 + 0.15*sin(137*v) + 0.29*noise
                let open = 0.34*sin(phase*2) + 0.215*sin(phase*3) + 0.128*sin(phase*4) + 0.08*sin(phase*5)
                let closed = 0.15*sin(phase*2) + 0.045*sin(phase*3)
                sample = 0.35*sin(phase) + lerp(open,closed,oo) + 0.067*noise
                env = window(v,0,0.14,0.54,0.95) * rasp * 0.78
            }
            if cue == .rumble { sample=(0.6*sin(phase)+noise)*(0.51+0.4*sin(49*u)) }
            if cue == .wake { sample+=(0.27*sin(3*phase)+0.17*sin(4*phase))*sin(.pi*u) }
            append(Int16(max(-1,min(1,sample*env))*23200))
        }
        return data
    }
}
