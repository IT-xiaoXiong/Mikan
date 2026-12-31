// Shared by the macOS asset builder and the WASI simulator. The atlas stores
// only the small independent objects. No part of the cat is pre-rendered.
enum PropFrames {
    static let cell = 160
    static let span: Float = 4.5
    static let columns = 16
    static let rows = 24

    static func index(_ p: WorldActor) -> Int {
        func loop(_ rate: Float) -> Int {
            let phase = (p.phase*rate).truncatingRemainder(dividingBy:1)
            return Int((phase+1)*16) % 16
        }
        let state = Int((sat(p.progress)*15).rounded())
        switch p.kind {
        case .paper: return 320+loop(1/tau)
        case .leaf: return 336+loop(1/tau)
        case .sunshine: return 352
        case .bug: return 368+loop(1/tau)
        case .cup: return 288+loop(1)
        case .pill: return 304+loop(1)
        case .none: return -1
        case .laser: return 224+loop(6/tau)
        case .feather: return 240+Int((sat((p.phase+1.25)/2.50)*15).rounded())
        case .box: return state
        case .bowl: return 16+state
        case .litter: return 32+(p.progress == 0.9 ? 24 : p.progress == 0.6 ? 16 : p.progress == 0.3 ? 8 : 0)+loop(2.22)/2
        case .bird:
            if let peck=p.peck { return (p.facing < 0 ? 256 : 272)+Int((sat(peck)*15).rounded()) }
            return (p.facing < 0 ? 64 : 80)+loop(22/tau)
        case .yarn: return (p.rollingLeft ? 96 : 112)+loop(1/tau)
        case .heart: return 128
        case .butterfly: return 144+loop(18/tau)
        case .fish: return (p.facing < 0 ? 160 : 176)+loop(4.6/tau)
        case .water: return (p.progress < 0.99 ? 208 : 192)+loop(1/0.32)
        }
    }

    #if !os(WASI)
    static func sample(row: Int, column: Int) -> WorldActor {
        let index: [WorldActorKind] = [.box,.bowl,.litter,.litter,.bird,.bird,.yarn,.yarn,.heart,.butterfly,.fish,.fish,.water,.water,.laser,.feather,.bird,.bird,.cup,.pill,.paper,.leaf,.sunshine,.bug]
        let state = Float(column)/15
        let phase = (Float(column)+0.01)/16
        let direction: Float = row%2 == 0 ? -1 : 1
        var p = WorldActor(kind:index[row],position:.zero,facing:direction,reveal:1,progress:state,
                           scale:Float(cell)/span)
        switch p.kind {
        case .paper,.leaf,.bug: p.phase = phase*tau
        case .cup,.pill: p.phase = phase
        case .laser: p.phase = phase*tau/6
        case .feather: p.phase = state*2.50-1.25
        case .bowl: p.phase = phase/0.85
        case .water:
            p.progress = row == 12 ? 1 : 0.67
            p.phase = phase*0.32
        case .litter:
            p.progress = row == 2 ? (column<8 ? 0 : 0.3) : (column<8 ? 0.6 : 0.9)
            p.phase = (Float(column%8)+0.01)/8/2.22
        case .bird where row >= 16: p.peck=state
        case .bird: p.phase = phase*tau/22
        case .yarn:
            p.phase = phase*tau
            p.velocity.x = direction
        case .butterfly: p.phase = phase*tau/18; p.progress = 0
        case .fish: p.phase = phase*tau/4.6; p.progress = 0
        default: break
        }
        return p
    }
    #endif
}
