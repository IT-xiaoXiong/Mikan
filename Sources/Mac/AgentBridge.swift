import AppKit
import Network
import Security

// 监听、偏好修改和窗口分发都顺序运行在主队列。只接受一次请求，不提供代理或静态文件服务。
@MainActor
final class AgentBridge {
    private static let tokenKey = "mikan.bridgeToken.v1"
    private let prefs: Preferences
    private let center: ReminderCenter
    private let defaults: UserDefaults?
    private let discovery: URL
    private var listener: NWListener?
    private var token = ""

    init(_ prefs: Preferences, directory: URL, defaults: UserDefaults?) {
        self.prefs = prefs
        center = prefs.reminders
        discovery = directory.appendingPathComponent("bridge.json")
        self.defaults = defaults
        center.changeBridge = { [weak self] enabled in
            if enabled { self?.start() } else { self?.stop() }
        }
        center.resetToken = { [weak self] in self?.rotate() }
        center.readToken = { [weak self] in self?.token }
        if center.enabled { start() }
    }

    private func newToken() throws -> String {
        var bytes = [UInt8](repeating:0,count:32)
        guard SecRandomCopyBytes(kSecRandomDefault,bytes.count,&bytes) == errSecSuccess else {
            throw CocoaError(.fileWriteUnknown)
        }
        return bytes.map { String(format:"%02x",$0) }.joined()
    }

    private func publish(port: UInt16, token: String) throws {
        let files = FileManager.default
        let folder = discovery.deletingLastPathComponent()
        try files.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let tmp = folder.appendingPathComponent(UUID().uuidString)
        let data = try JSONSerialization.data(withJSONObject:["port":port,"token":token])
        guard files.createFile(atPath:tmp.path,contents:data,attributes:[.posixPermissions:0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        guard rename(tmp.path,discovery.path) == 0 else {
            try? files.removeItem(at:tmp)
            throw CocoaError(.fileWriteUnknown)
        }
        self.token = token
        defaults?.set(token,forKey:Self.tokenKey)
        center.port = port
    }

    private func rotate() {
        guard let port = center.port else { return }
        do {
            try publish(port:port,token:newToken())
            center.feedback = "已重置 Token，旧凭据已失效。"
        } catch { center.feedback = "重置失败，请检查本机配置目录权限。" }
    }

    func stop() {
        guard let listener else { return }
        listener.cancel()
        self.listener = nil
        token = ""
        center.port = nil
        center.feedback = ""
        if FileManager.default.fileExists(atPath:discovery.path) {
            do { try FileManager.default.removeItem(at:discovery) }
            catch { center.feedback = "协同已停止，无法移除本机发现文件。" }
        }
    }

    private func fail() {
        center.enabled = false
        center.feedback = "无法开启本机协同，请检查网络与配置目录权限。"
    }

    private func start(port: NWEndpoint.Port = 48291) {
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host:.ipv4(.loopback),port:port)
            let server = try NWListener(using:parameters)
            listener = server
            server.stateUpdateHandler = { [weak self,weak server] state in
                MainActor.assumeIsolated {
                    guard let self, let server, self.listener === server else { return }
                    switch state {
                    case .ready:
                        guard let port = server.port else { self.fail(); return }
                        do {
                            let secret = try self.defaults?.string(forKey:Self.tokenKey) ?? self.newToken()
                            try self.publish(port:port.rawValue,token:secret)
                            self.center.feedback = "已连接本机回环地址。请妥善保管 Token。"
                        } catch { self.fail() }
                    case let .failed(error):
                        if case .posix(.EADDRINUSE) = error, port != .any { self.start(port:.any) }
                        else { self.fail() }
                    default: break
                    }
                }
            }
            server.newConnectionHandler = { [weak self,weak server] connection in
                MainActor.assumeIsolated {
                    guard let self, let server, self.listener === server else { connection.cancel(); return }
                    connection.start(queue:.main)
                    self.receive(connection,server:server,data:Data())
                    DispatchQueue.main.asyncAfter(deadline:.now()+5) { [weak connection] in connection?.cancel() }
                }
            }
            server.start(queue:.main)
        } catch { fail() }
    }

    private func receive(_ connection: NWConnection, server: NWListener, data: Data) {
        connection.receive(minimumIncompleteLength:1,maximumLength:16384) { [weak self] chunk,_,complete,error in
            MainActor.assumeIsolated {
                guard let self, self.listener === server, error == nil else { connection.cancel(); return }
                var bytes = data
                if let chunk { bytes.append(chunk) }
                let code: Int
                let result: [String:Any]
                do {
                    guard let request = try AgentRequest.parse(http:bytes,token:self.token,now:Date()) else {
                        if complete { connection.cancel() }
                        else { self.receive(connection,server:server,data:bytes) }
                        return
                    }
                    result = try self.dispatch(request)
                    code = 200
                } catch {
                    code = (error as? AgentRequest.Failure)?.rawValue ?? 400
                    result = ["ok":false,"error":HTTPURLResponse.localizedString(forStatusCode:code)]
                }
                let body = (try? JSONSerialization.data(withJSONObject:result)) ?? Data()
                let reason = code == 200 ? "OK" : "Error"
                var response = Data("HTTP/1.1 \(code) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8)
                response.append(body)
                connection.send(content:response,completion:.contentProcessed { _ in connection.cancel() })
            }
        }
    }

    func handle(url: URL) {
        guard center.enabled else { return }
        do { _ = try dispatch(AgentRequest.parse(url:url,now:Date())) }
        catch { center.feedback = "无法识别这条蜜柑链接，请检查参数。" }
    }

    private func dispatch(_ request: AgentRequest) throws -> [String:Any] {
        switch request {
        case .health:
            return ["ok":true,"online":true,"mode":String(describing:prefs.options.top.scope),
                    "onTop":prefs.onTop,"version":Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""]
        case let .notify(message):
            center.notify(message)
            return ["ok":true,"id":message.id]
        case let .status(value,message):
            center.update(value,message:message)
            if let message { return ["ok":true,"id":message.id] }
        case let .script(script):
            center.run(script)
        case let .preview(input):
            let draft = try prefs.customCats.importDraft(from:input)
            prefs.customCats.presentStudio(draft:draft)
        case let .dismiss(id):
            center.dismiss(id)
        }
        return ["ok":true]
    }
}
