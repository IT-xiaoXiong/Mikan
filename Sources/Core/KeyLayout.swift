import Foundation

// The typist faces the viewer. Q is on the right and the space bar is
// closest to the cat. Digit and punctuation IDs locate caps, never glyphs.
enum KeyLayout {
    static let grid = V4(0.185, 0.16, -1.56, 0.16) // horizontal / row pitch, board y, foreshortening
    static let halfWidth: Float = 7.75
    static let home = [V2(2.5 * grid.x,0), V2(-2.5 * grid.x,0)]
    static let space: UInt8 = 27, enter: UInt8 = 28, erase: UInt8 = 29, tab: UInt8 = 30
    static let left: UInt8 = 128, right: UInt8 = 129, up: UInt8 = 130, down: UInt8 = 131
    static let leftShift: UInt8 = 132, rightShift: UInt8 = 133
    static let bar = V2(0,2*grid.y)

    struct Key {
        let paw: Int // Leg 0 is on the viewer's right.
        let center: V2
    }

    // Each run describes the first and last unit key, vertical position and
    // outer edge. The larger end keys fill the remaining width in the shader.
    private static let groups: [(Float, String)] = [
        (7.25, "`1234567890-="), (4.75, "QWERTYUIOP[]\\"),
        (4.50, "ASDFGHJKL;'"), (4.00, "ZXCVBNM,./")
    ]
    static let runs = groups.enumerated().map { row, group in
        V4(group.0, group.0 - Float(group.1.utf8.count-1), Float(row-2)*grid.y, halfWidth)
    }
    private static let keys: [UInt8:Key] = {
        var result = [UInt8:Key]()
        func place(_ id: UInt8, _ column: Float, _ y: Float) {
            result[id] = Key(paw:column >= 0 ? 0 : 1, center:V2(column*grid.x,y))
        }
        for (row,group) in groups.enumerated() {
            let run = runs[row]
            for (column,byte) in group.1.utf8.enumerated() {
                let id = (65...90).contains(byte) ? byte-64 : byte
                place(id, run.x-Float(column), run.z)
            }
        }
        for (row, id) in [(0,erase),(1,tab),(2,enter),(3,leftShift),(3,rightShift)] {
            let run = runs[row]
            let onLeft = id == tab || id == leftShift
            place(id, onLeft ? (run.w+run.x+0.5)/2 : (run.y-0.5-run.w)/2, run.z)
        }
        place(left,-5.25,bar.y)
        place(right,-7.25,bar.y)
        place(up,-6.25,bar.y-grid.y/4)
        place(down,-6.25,bar.y+grid.y/4)
        return result
    }()

    static func key(_ id: UInt8) -> Key? { keys[id] }

    static func screen(_ key: V2) -> V2 {
        V2(key.x / (1 + key.y * grid.w), key.y + grid.z)
    }
}
