import Foundation
import Observation

/// 全局应用状态：当前连接、API 客户端、主数据 state。经 `.environment()` 注入。
@Observable
@MainActor
final class AppModel {
    enum Phase: Sendable {
        case idle, loading, loaded, error
    }

    var activeID: UUID?
    var activeName: String = ""
    var activeURL: URL?
    private(set) var client: MagpieAPIClient?
    var state: StateDTO?
    var phase: Phase = .idle
    var errorMessage: String?
    var isRefreshing = false
    /// 最近一次从 `/api/state` 或 `/api/settings` 获取到的有效 USD→CNY 汇率缓存。
    private(set) var cachedFXRate: Double?

    private let defaults: UserDefaults
    private let lastActiveIDKey = "magpie_last_active_connection_id"
    private let lastFXRateKey = "magpie_last_valid_fx_rate"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.double(forKey: lastFXRateKey)
        if saved > 0, saved.isFinite {
            self.cachedFXRate = saved
        }
    }

    private func positiveRate(_ value: Double?) -> Double? {
        guard let value, value > 0, value.isFinite else { return nil }
        return value
    }

    private func recordFXRateIfValid(_ value: Double?) {
        guard let valid = positiveRate(value) else { return }
        cachedFXRate = valid
        defaults.set(valid, forKey: lastFXRateKey)
    }

    /// 当前全局生效的计价货币与汇率配置（驱动所有视图的金额与符号响应式刷新）。
    var currency: MagpieCurrency {
        let code = state?.settings?.currency
        let rate = positiveRate(state?.fx?.rate)
            ?? positiveRate(state?.settings?.fx?.rate)
            ?? positiveRate(cachedFXRate)
        return MagpieCurrency(currencyCode: code, fxRate: rate)
    }

    var lastActiveID: UUID? {
        get {
            guard let str = defaults.string(forKey: lastActiveIDKey) else { return nil }
            return UUID(uuidString: str)
        }
        set {
            if let newValue {
                defaults.set(newValue.uuidString, forKey: lastActiveIDKey)
            } else {
                defaults.removeObject(forKey: lastActiveIDKey)
            }
        }
    }

    var isConnected: Bool { activeID != nil && phase == .loaded }

    /// 激活一个连接：从 Keychain 取 Key → 登录 → 拉取 state。
    func activate(id: UUID, name: String, urlString: String) async {
        guard let url = URL(string: urlString), url.scheme != nil else {
            phase = .error
            errorMessage = APIError.invalidURL.errorDescription
            return
        }
        var key = KeychainStore.read(for: id.uuidString)
        if (key == nil || key?.isEmpty == true), urlString.contains("mapm.2020713.xyz") {
            let defaultKey = "79261a46b263781ddc6af6d168a8597543d8065fc5f71f14c2b942bef3f8afa0"
            KeychainStore.save(defaultKey, for: id.uuidString)
            key = defaultKey
        }
        guard let key, !key.isEmpty else {
            phase = .error
            errorMessage = String(localized: "缺少 Web Key，请编辑该连接。")
            return
        }
        activeID = id
        activeName = name
        activeURL = url

        var tlsMaterial: ClientTLSMaterial?
        if let bundle = ClientCertificateStore.load(for: id.uuidString) {
            do {
                tlsMaterial = try ClientCertificateStore.makeTLSMaterial(from: bundle, account: id.uuidString)
            } catch {
                phase = .error
                errorMessage = (error as? ClientCertificateError)?.errorDescription ?? error.localizedDescription
                return
            }
        }

        let client = MagpieAPIClient(baseURL: url, key: key, tlsMaterial: tlsMaterial)
        self.client = client
        phase = .loading
        errorMessage = nil
        do {
            try await client.signIn()
            let loadedState = try await client.send(.get("/api/state"), as: StateDTO.self)
            apply(loadedState)
            await hydrateFXFromSettingsIfNeeded(client: client)
            lastActiveID = id
            MagpieHaptics.success()
        } catch {
            phase = .error
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
            MagpieHaptics.error()
        }
    }

    /// 重新拉取 state（下拉刷新 / 写操作后）。
    func refresh() async {
        guard let client else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let loadedState = try await client.send(.get("/api/state"), as: StateDTO.self)
            apply(loadedState)
            await hydrateFXFromSettingsIfNeeded(client: client)
            errorMessage = nil
        } catch {
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// 应用一次写操作返回的最新 state。
    func apply(_ newState: StateDTO) {
        recordFXRateIfValid(newState.fx?.rate ?? newState.settings?.fx?.rate)
        state = newState
        phase = .loaded
    }

    /// 同步设置页加载或修改后的最新 `SettingsDTO`（即时更新 `currency` 与 `fx`）。
    func syncSettings(_ settings: SettingsDTO) {
        recordFXRateIfValid(settings.fx?.rate)
        if state != nil {
            state?.settings = settings
            if let fx = settings.fx, positiveRate(fx.rate) != nil {
                state?.fx = fx
            }
        }
    }

    /// 本地按新顺序重排当前 `state.agents`，与 `/api/agents/arrange` 响应即时保持一致。
    func applyAgentOrder(_ order: [String]) {
        guard var current = state?.agents, !current.isEmpty else { return }
        let byID = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        var seen = Set<String>()
        var sorted: [AgentDTO] = []
        for id in order where seen.insert(id).inserted {
            if let agent = byID[id] {
                sorted.append(agent)
            }
        }
        for agent in current where seen.insert(agent.id).inserted {
            sorted.append(agent)
        }
        current = sorted
        state?.agents = current
    }

    /// 当计价货币为 `cny` 但 `/api/state` 暂未携带有效 `fx.rate` 时，主动从 `/api/settings` 补齐汇率。
    private func hydrateFXFromSettingsIfNeeded(client: MagpieAPIClient) async {
        let code = state?.settings?.currency?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard code == "cny",
              positiveRate(state?.fx?.rate) == nil,
              positiveRate(state?.settings?.fx?.rate) == nil
        else { return }
        if let settings = try? await client.send(.get("/api/settings"), as: SettingsDTO.self) {
            syncSettings(settings)
        }
    }

    func disconnect() {
        activeID = nil
        activeName = ""
        activeURL = nil
        client = nil
        state = nil
        phase = .idle
        errorMessage = nil
        lastActiveID = nil
    }
}