import MikanWire
#if os(WASI)
import WASILibc
#else
import Foundation

// 允许 macOS 直接检查整条 Swift 桥接链。WASI 使用 WallClock 的等价秒数类型。
extension Date {
    init(seconds: Double) { self.init(timeIntervalSince1970:seconds) }
}
#endif

// The host copies one checked, pointer-free record at a time. Never let a
// native pointer outlive a call into Swift: WASM memory can grow on any call.
private let buffer = UnsafeMutableRawPointer.allocate(byteCount:Int(WIRE_BYTES),alignment:16)
@_cdecl("pet_buffer")
public func petBuffer() -> UnsafeMutableRawPointer { buffer }

private func readString<T>(_ field: T) -> String {
    withUnsafeBytes(of:field) { String(decoding:$0.bindMemory(to:UInt16.self).prefix { $0 != 0 },as:UTF16.self) }
}
private func writeString<T>(_ s: String, _ field: inout T) {
    withUnsafeMutableBytes(of:&field) { raw in
        let d = raw.bindMemory(to:UInt16.self)
        var n = 0
        for code in s.utf16.prefix(d.count-1) { d[n] = code; n += 1 }
        d[n] = 0
    }
}

private extension WireCat {
    var recipe: CustomCatRecipe? {
        let v = traits
        guard let p = CatPattern(rawValue:Int(pattern)), let h = CatHat(rawValue:Int(hat)),
              let n = CatNeck(rawValue:Int(neck)), flags >= 0, flags < 512, flags & 255 < 192 else { return nil }
        var cat = CustomCatRecipe(id:String(localID),name:readString(name),pattern:p,
            fur:RGBColor(colors.0),pat1:RGBColor(colors.1),pat2:RGBColor(colors.2),eye:RGBColor(colors.3),
            eye2:eye2 == 0 ? nil : RGBColor(eye2),hat:h,neck:n,
            personality:CatPersonality(appetite:v.0,playfulness:v.1,laziness:v.2,affection:v.3,shyness:v.4))
        cat.styleFlags = UInt8(flags & 255)
        if flags & Int32(CHIN_DIFFERS) != 0 { cat.whiteChin = !cat.socks }
        return cat
    }
    init(_ r: CustomCatRecipe) {
        self.init()
        localID = UInt32(r.id) ?? 0
        pattern = Int32(r.pattern.rawValue)
        hat = Int32(r.hat.rawValue)
        neck = Int32(r.neck.rawValue)
        flags = Int32(r.styleFlags) | (r.whiteChin == r.socks ? 0 : Int32(CHIN_DIFFERS))
        func rgb(_ c: RGBColor) -> UInt32 {
            UInt32((c.r*255).rounded()) << 16 | UInt32((c.g*255).rounded()) << 8 | UInt32((c.b*255).rounded())
        }
        colors = (rgb(r.fur),rgb(r.pat1),rgb(r.pat2),rgb(r.eye))
        eye2 = r.eye2.map { 0x1000000 | rgb($0) } ?? 0
        let p = r.personality
        traits = (p.appetite,p.playfulness,p.laziness,p.affection,p.shyness)
        writeString(r.name,&name)
    }
}

private extension WireScript {
    // 将旧台词改成 wait 后回传给编辑器，后续预览、编辑和保存仍走严格校验。
    mutating func restorePauses() {
        guard (1...Int32(MAX_STEPS)).contains(count) else { return }
        let n = Int(count)
        withUnsafeMutableBytes(of:&steps) { raw in
            let steps = raw.bindMemory(to:WireStep.self)
            for i in 0..<n where steps[i].op == 3 && ScriptStep.isLegacyPause(readString(steps[i].arg)) {
                steps[i].op = 4
                writeString("",&steps[i].arg)
            }
        }
    }

    func decode() -> ActionScript? {
        // 桥接只还原指令，所有 kind 由下方 ActionScript(steps:) 按共享注册表校验。
        guard (1...Int32(MAX_STEPS)).contains(count) else { return nil }
        var result = [ScriptStep]()
        return withUnsafeBytes(of:steps) { raw in
            for s in raw.bindMemory(to:WireStep.self).prefix(Int(count)) {
                let v = readString(s.arg)
                switch s.op {
                case 0: result.append(.move(side:v))
                case 1: result.append(.pose(kind:v,duration:s.duration))
                case 2: result.append(.prop(kind:v,duration:s.duration))
                case 3: result.append(.say(text:v,duration:s.duration))
                case 4: result.append(.wait(seconds:s.duration))
                default: return nil
                }
            }
            return try? ActionScript(steps:result)
        }
    }
}

private extension WireRule {
    init(_ preset: ReminderRule, index: Int) {
        self.init()
        id = Int32(index+1)
        sticky = preset.sticky ? 1 : 0
        retry = Int32(preset.retryMinutes)
        action = Int32(ReminderAction.allCases.firstIndex(of:preset.action)!)
        writeString(preset.title,&title)
        writeString(preset.body,&body)
        interval = 30
        toHour = 24
        timeCount = 1
        days = 62
        var first = 540
        switch preset.schedule {
        case .interval(let n): interval = Int32(n)
        case .daily(let h,let m): cycle = 1; first = h*60+m
        case .weekly(let d,let h,let m):
            cycle = 2; first = h*60+m
            days = d.reduce(0) { $0 | 1 << ($1-1) }
        }
        withUnsafeMutableBytes(of:&times) { $0.storeBytes(of:UInt16(first),as:UInt16.self) }
    }
    var rule: ReminderRule? {
        let actions = ReminderAction.allCases
        guard id > 0, (1...1440).contains(retry), actions.indices.contains(Int(action)),
              (0...2).contains(cycle), !readString(title).isEmpty else { return nil }
        var timesOfDay = [Int]()
        let schedule: ReminderSchedule
        var hours: Range<Int>?
        if cycle == 0 {
            guard (1...1440).contains(interval), fromHour >= 0, toHour <= 24, fromHour < toHour else { return nil }
            if fromHour > 0 || toHour < 24 { hours = Int(fromHour)..<Int(toHour) }
            schedule = .interval(minutes:Int(interval))
        } else {
            guard (1...1440).contains(timeCount) else { return nil }
            timesOfDay = withUnsafeBytes(of:times) { $0.bindMemory(to:UInt16.self).prefix(Int(timeCount)).map(Int.init) }
            guard timesOfDay.allSatisfy({ $0<1440 }) else { return nil }
            let t = timesOfDay.removeFirst()
            if cycle == 1 { schedule = .daily(hour:t/60,minute:t%60) }
            else {
                guard (1...127).contains(days),timesOfDay.isEmpty else { return nil }
                let week = (1...7).filter { days & (1 << ($0-1)) != 0 }
                schedule = .weekly(weekdays:week,hour:t/60,minute:t%60)
            }
        }
        let parsed = script.decode()
        guard script.count == 0 || parsed != nil else { return nil }
        return ReminderRule(id:String(id),title:readString(title),body:readString(body),schedule:schedule,
            action:actions[Int(action)],sticky:sticky != 0,retryMinutes:Int(retry),enabled:enabled != 0,
            script:parsed,activeHours:hours,additionalTimes:timesOfDay)
    }
}

private extension WireNote {
    var payload: AgentRequest.Payload? {
        let actions = ReminderAction.allCases, states = AgentState.allCases
        guard actions.indices.contains(Int(action)), states.indices.contains(Int(state)), (0...2).contains(placement) else { return nil }
        func optional(_ value: String) -> String? { value.isEmpty ? nil : value }
        var p = AgentRequest.Payload()
        p.source = optional(readString(source))
        p.task_id = optional(readString(taskID))
        p.heartbeat = heartbeat != 0
        p.body = readString(body)
        p.title = optional(readString(title))
        p.id = optional(readString(id))
        p.callback = optional(readString(callback))
        p.action = actions[Int(action)]
        p.state = states[Int(state)]
        p.sticky = sticky != 0
        p.urgent = urgent != 0
        p.placement = ["auto","followCat","alwaysTopRight"][Int(placement)]
        if retry != 0 { p.retryMinutes = Int(retry) }
        if snooze != 0 { p.snoozeMinutes = Int(snooze) }
        if ttl != 0 { p.ttl = Int(ttl) }
        return p
    }
}

struct Workbench {
    var draft: CustomCatRecipe?
    private var rehearsal = Delivery()
    private var previewScript: ActionScript?
    private var lastID = -1
    private var lastTime: Float = 0

    // Preview runs the same performance without enqueuing a real reminder,
    // playing sound or moving the desktop pet.
    mutating func preview(action id: Int, time: Float, options: Options) -> (Pose, WorldActor?) {
        let action = ReminderAction.allCases[id]
        let dt = min(1/15, max(0, time-lastTime))
        if id != lastID || time <= lastTime || !rehearsal.active {
            rehearsal = Delivery()
            if action == .custom, let previewScript { rehearsal.runner.play(previewScript) }
            else { rehearsal.action = action }
        }
        lastID = id
        lastTime = time
        var pose = Pose()
        pose.time = time
        pose.yaw = -0.28 + 0.07*sin(time*1.5)
        var cue: Cue?
        rehearsal.prepare(dt)
        rehearsal.perform(dt,center:.zero,unit:1,pose:&pose,cue:&cue,options:options)
        return (pose,rehearsal.actor)
    }
    private var director = MessageDirector(rules:[],now:Date(seconds:0))
    private var pendingRules = [ReminderRule]()
    private var current: CompanionMessage?
    private var count = 0, lastRevision = 0
    private var serial: Int32 = 0
    private var placement = BubblePlacement.followCat

    mutating func exchange(_ op: Int, _ value: Int32, _ now: Date,
                           motion: inout Motion, options: inout Options) -> Int32 {
        let index = Int(value)
        switch op {
        case VISIT_START:
            let choice = buffer.load(as:WireVisit.self)
            var guest = options
            if index == -1 {
                guard let cat = choice.cat.recipe else { return 0 }
                guest.activeCustomCat = cat
            } else {
                guard let coat = Coat(rawValue:index) else { return 0 }
                guest.select(coat)
                guest.nature = Temperament(rawValue:Int(choice.nature)-1) ?? coat.traits.nature
                guest.coatTail = TailStyle(index:Int(choice.tail))
            }
            return motion.visit(guest,resident:options) ? 1 : 0
        case VISIT_END: motion.endVisit()
        case VISIT_ACTIVE: return motion.guestID == nil ? 0 : 1
        case CAT_USE, CAT_DRAFT:
            let cat = value == 0 ? nil : buffer.load(as:WireCat.self).recipe
            guard value == 0 || cat != nil else { return 0 }
            if op == CAT_USE { options.activeCustomCat = cat } else { draft = cat }
        case CAT_FORMAT:
            guard var cat = buffer.load(as:WireCat.self).recipe,
                  let name = CustomCatRecipe.validName(cat.name) else { return 0 }
            cat.name = name
            buffer.storeBytes(of:WireCat(cat),as:WireCat.self)
        case CAT_PRESET:
            let templates = CustomCatRecipe.inspirations
            if index < Int(PERSONALITY_BASE), templates.indices.contains(index) {
                buffer.storeBytes(of:WireCat(templates[index]),as:WireCat.self)
            } else if PersonalityPreset.allCases.indices.contains(index-Int(PERSONALITY_BASE)),
                      var cat = buffer.load(as:WireCat.self).recipe {
                cat.personality = PersonalityPreset.allCases[index-Int(PERSONALITY_BASE)].personality
                buffer.storeBytes(of:WireCat(cat),as:WireCat.self)
            } else { return 0 }
        case CAT_PHOTO:
            guard var cat = buffer.load(as:WireCat.self).recipe else { return 0 }
            let side = Int(PHOTO_SIDE)
            let input = (buffer+MemoryLayout<WireCat>.stride).assumingMemoryBound(to:UInt32.self)
            let pixels: [V3?] = (0..<(side*side)).map { i in
                input[i] >> 24 >= 224 ? RGBColor(input[i]).vector : nil
            }
            guard let found = CatPhotoCoat.classify(pixels,side:side,centered:value != 0) else { return 0 }
            found.apply(to:&cat)
            buffer.storeBytes(of:WireCat(cat),as:WireCat.self)
        case CAT_FIELDS:
            var fields = [String:Any]()
            for i in 0..<Int(WIRE_FIELD_COUNT) {
                let f = buffer.load(fromByteOffset:i*MemoryLayout<WireField>.stride,as:WireField.self)
                let key = readString(f.key)
                if key.isEmpty { break }
                fields[key] = readString(f.value)
            }
            guard let cat = RecipeShareCode.parse(fields) else { return 0 }
            buffer.storeBytes(of:WireCat(cat),as:WireCat.self)
        case RULES_START: pendingRules.removeAll(keepingCapacity:true)
        case RULES_ADD, RULE_DEMO, RULE_RESTORE:
            var wire = buffer.load(as:WireRule.self)
            if op == RULE_RESTORE { wire.script.restorePauses() }
            guard let rule = wire.rule else { return 0 }
            if op == RULE_RESTORE { buffer.storeBytes(of:wire,as:WireRule.self) }
            if op == RULE_DEMO { director.notify(rule.message(at:now),now:now) }
            else if value == 0 { pendingRules.append(rule) }
        case RULES_APPLY:
            director.replace(pendingRules,now:now)
            pendingRules.removeAll()
        case RULE_DEFAULT:
            guard ReminderRule.presets.indices.contains(index) else { return 0 }
            buffer.storeBytes(of:WireRule(ReminderRule.presets[index],index:index),as:WireRule.self)
        case NOTE_PUSH, NOTE_STATE:
            var note = buffer.load(as:WireNote.self)
            guard let p = note.payload, let request = try? AgentRequest.message(p,status:op == NOTE_STATE,now:now) else { return 0 }
            let id: String
            switch request {
            case let .status(presence,message):
                director.update(presence,message:message,now:now)
                id = message?.id ?? ""
            case let .notify(message):
                director.notify(message,now:now)
                id = message.id
            default: return 0
            }
            writeString(id,&note.id)
            buffer.storeBytes(of:note,as:WireNote.self)
        case SCRIPT_PREVIEW:
            previewScript = value == 0 ? nil : buffer.load(as:WireScript.self).decode()
            lastID = -1
            if value != 0 && previewScript == nil { return 0 }
        case SCRIPT_CHECK, NOTE_SCRIPT:
            guard let script = buffer.load(as:WireScript.self).decode() else { return 0 }
            if op == NOTE_SCRIPT { director.run(script) }
        case NOTE_DISMISS:
            let id = readString(buffer.load(as:WireNote.self).id)
            guard !id.isEmpty else { return 0 }
            director.dismiss(id,now:now)
        case NOTE_RESPOND:
            guard let card = current, value == serial || value == -serial else { return 0 }
            director.respond(card,snooze:value<0,now:now)
        case NOTE_RESUME: director.resume()
        case NOTE_SYNC:
            let next: BubblePlacement = value == 0 ? .followCat : .alwaysTopRight
            if placement != next { current = nil }
            placement = next
            director.advance(&motion,now:now,placement:placement)
        case NOTE_LAYOUT:
            var box = buffer.load(as:WireBubble.self)
            let hat = options.activeCustomCat.map { $0.hat != .none } ?? (options.decoration != .none)
            let layout = BubbleClearance(catCenter:V2(box.x,box.y),effectiveSize:box.size,hasHat:hat,
                hasBottomPanel:motion.pose.activity.hasBottomPanel,onTop:box.onTop != 0,pinned:box.pinned != 0,cardSize:V2(box.width,box.height),
                visibleFrame:V4(box.left,box.bottom,box.right,box.top),topLimitY:box.top)
            box.x = layout.cardOrigin.x
            box.y = layout.cardOrigin.y
            box.tip = layout.tip
            box.catLeft = layout.catBounds.x
            box.catBottom = layout.catBounds.y
            box.catRight = layout.catBounds.z
            box.catTop = layout.catBounds.w
            box.direction = layout.tail == .bottom ? -1 : layout.tail == .top ? 1 : 0
            buffer.storeBytes(of:box,as:WireBubble.self)
        case NOTE_TEAM:
            let jobs = director.pool.activeSources
            let size = Int(JOBS_PER_PAGE), page = max(0,min(index,(jobs.count-1)/size))
            var team = WireTeam()
            team.total = Int32(jobs.count)
            team.page = Int32(page)
            withUnsafeMutableBytes(of:&team.jobs) { raw in
                for (i,job) in jobs.dropFirst(page*size).prefix(size).enumerated() {
                    var row = WireJob()
                    row.state = Int32(AgentState.allCases.firstIndex(of:job.state) ?? 0)
                    writeString(job.source,&row.label)
                    raw.storeBytes(of:row,toByteOffset:i*MemoryLayout<WireJob>.stride,as:WireJob.self)
                }
            }
            buffer.storeBytes(of:team,as:WireTeam.self)
        case NOTE_VIEW:
            let card = director.card(motion,now:now)
            let queued = director.queue.pending.count
            if card != current || count != queued || lastRevision != director.queue.revision {
                current = card
                count = queued
                lastRevision = director.queue.revision
                serial = serial == Int32.max ? 1 : serial+1
            }
            guard let card else { return 0 }
            if serial == value { return serial }
            var output = WireCard()
            output.kind = Int32(card.cardKind.rawValue)
            output.pending = Int32(queued)
            output.revision = serial
            output.note.placement = (card.placement ?? placement) == .alwaysTopRight ? 2 : 1
            output.note.snooze = Int32(card.effectiveSnoozeMinutes)
            output.note.sticky = card.sticky ? 1 : 0
            writeString(card.id,&output.note.id)
            writeString(card.source,&output.note.source)
            writeString(card.title,&output.note.title)
            writeString(card.body,&output.note.body)
            writeString(card.callbackURL?.absoluteString ?? "",&output.note.callback)
            buffer.storeBytes(of:output,as:WireCard.self)
            return serial
        default: return 0
        }
        return 1
    }
}
