import SwiftData
import SwiftUI

// MARK: - 官方全量页面定义
/// 包含 Magpie Remote 支持的所有功能页面及其元数据与目标视图。
enum AppPage: String, Hashable, CaseIterable, Identifiable {
    case agents
    case sessions
    case library
    case providers
    case routing
    case groups
    case gateway
    case usage
    case masking
    case plugins
    case settings
    case about
    case more

    var id: String { rawValue }

    var title: String {
        switch self {
        case .agents: return String(localized: "Agents")
        case .sessions: return String(localized: "会话")
        case .library: return String(localized: "知识库")
        case .providers: return String(localized: "模型")
        case .routing: return String(localized: "路由历史")
        case .groups: return String(localized: "路由组")
        case .gateway: return String(localized: "网关")
        case .usage: return String(localized: "用量统计")
        case .masking: return String(localized: "脱敏规则")
        case .plugins: return String(localized: "扩展插件")
        case .settings: return String(localized: "客户端设置")
        case .about: return String(localized: "关于")
        case .more: return String(localized: "更多")
        }
    }

    var shortTitle: String {
        switch self {
        case .agents: return String(localized: "Agents")
        case .sessions: return String(localized: "会话")
        case .library: return String(localized: "知识库")
        case .providers: return String(localized: "模型")
        case .routing: return String(localized: "路由")
        case .groups: return String(localized: "路由组")
        case .gateway: return String(localized: "网关")
        case .usage: return String(localized: "用量")
        case .masking: return String(localized: "脱敏")
        case .plugins: return String(localized: "插件")
        case .settings: return String(localized: "设置")
        case .about: return String(localized: "关于")
        case .more: return String(localized: "更多")
        }
    }

    var subtitle: String {
        switch self {
        case .agents: return String(localized: "智能体与执行器")
        case .sessions: return String(localized: "历史对话与记录")
        case .library: return String(localized: "技能、指令与记忆")
        case .providers: return String(localized: "模型接入与鉴权")
        case .routing: return String(localized: "实时决策链与备选")
        case .groups: return String(localized: "策略与负载均衡")
        case .gateway: return String(localized: "调用密钥与权限")
        case .usage: return String(localized: "消耗与配额走势")
        case .masking: return String(localized: "敏感数据过滤")
        case .plugins: return String(localized: "扩展插件与市场")
        case .settings: return String(localized: "服务器与偏好设置")
        case .about: return String(localized: "版本、致谢与隐私")
        case .more: return String(localized: "全部页面与系统设置")
        }
    }

    var icon: String {
        switch self {
        case .agents: return "terminal"
        case .sessions: return "bubble.left.and.bubble.right"
        case .library: return "books.vertical"
        case .providers: return "key.radiowaves.forward"
        case .routing: return "arrow.triangle.branch"
        case .groups: return "square.3.layers.3d"
        case .gateway: return "server.rack"
        case .usage: return "chart.bar.xaxis"
        case .masking: return "shield.lefthalf.filled"
        case .plugins: return "puzzlepiece.extension"
        case .settings: return "gearshape"
        case .about: return "info.circle"
        case .more: return "ellipsis.circle.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .agents: return [MagpieTheme.accent, Color(hex: "6366f1")]
        case .sessions: return [Color(hex: "0284c7"), Color(hex: "2563eb")]
        case .library: return [Color(hex: "8b5cf6"), Color(hex: "7c3aed")]
        case .providers: return [Color(hex: "f59e0b"), Color(hex: "d97706")]
        case .routing: return [Color(hex: "9333ea"), Color(hex: "6b21a8")]
        case .groups: return [Color(hex: "0ea5e9"), Color(hex: "0284c7")]
        case .gateway: return [Color(hex: "ea580c"), Color(hex: "c2410c")]
        case .usage: return [Color(hex: "10b981"), Color(hex: "059669")]
        case .masking: return [Color(hex: "14b8a6"), Color(hex: "0d9488")]
        case .plugins: return [Color(hex: "ec4899"), Color(hex: "db2777")]
        case .settings: return [Color(hex: "64748b"), Color(hex: "334155")]
        case .about: return [MagpieTheme.accent, MagpieTheme.purple]
        case .more: return [MagpieTheme.accent, MagpieTheme.purple]
        }
    }

    var primaryColor: Color {
        colors.first ?? MagpieTheme.accent
    }

    @MainActor
    @ViewBuilder
    var destination: some View {
        switch self {
        case .agents: AgentsView()
        case .sessions: SessionsView()
        case .library: LibraryView()
        case .providers: ProvidersView()
        case .routing: RoutingView()
        case .groups: GroupsView()
        case .gateway: GatewayView()
        case .usage: UsageView()
        case .masking: MaskingView()
        case .plugins: PluginsView()
        case .settings: SettingsView()
        case .about: AboutView()
        case .more: MoreView()
        }
    }
}

// MARK: - 底部 TabBar 自定义存储中心
@MainActor
@Observable
final class TabStore {
    static let shared = TabStore()

    static let minPinned = 2
    static let maxPinned = 4
    static let defaultPinned: [AppPage] = [.agents, .sessions, .library, .providers]

    private let defaults: UserDefaults
    private let storageKey: String

    var pinnedTabs: [AppPage] {
        didSet {
            save()
        }
    }

    init(defaults: UserDefaults = .standard, storageKey: String = "magpie_custom_tabs_v2") {
        self.defaults = defaults
        self.storageKey = storageKey
        if let raw = defaults.string(forKey: storageKey) {
            let keys = raw.split(separator: ",").map { String($0) }
            var seen: Set<AppPage> = []
            var loaded: [AppPage] = []
            for key in keys {
                if let page = AppPage(rawValue: key), page != .more, seen.insert(page).inserted {
                    loaded.append(page)
                }
            }
            if loaded.count >= Self.minPinned {
                let clamped = Array(loaded.prefix(Self.maxPinned))
                self.pinnedTabs = clamped
                if clamped.count != loaded.count {
                    save()
                }
                return
            }
        }
        self.pinnedTabs = Self.defaultPinned
    }

    var unpinnedTabs: [AppPage] {
        AppPage.allCases.filter { $0 != .more && !pinnedTabs.contains($0) }
    }

    func pinTab(_ page: AppPage) {
        guard page != .more else { return }
        guard !pinnedTabs.contains(page) else { return }
        guard pinnedTabs.count < Self.maxPinned else { return }
        pinnedTabs.append(page)
    }

    func unpinTab(_ page: AppPage) {
        guard pinnedTabs.count > Self.minPinned else { return }
        pinnedTabs.removeAll { $0 == page }
    }

    func moveTab(fromOffsets: IndexSet, toOffset: Int) {
        pinnedTabs.move(fromOffsets: fromOffsets, toOffset: toOffset)
    }

    func resetToDefault() {
        pinnedTabs = Self.defaultPinned
    }

    private func save() {
        let raw = pinnedTabs.map(\.rawValue).joined(separator: ",")
        defaults.set(raw, forKey: storageKey)
    }
}

// MARK: - 主界面 TabView
/// 与官方 Web UI 结构对齐，全面采用 iOS 26/27 Apple 原生 Liquid Glass 语言：
/// - iPhone（compact）：真原生 `UITabBarController`（自定义 2–4 个常用 Tab + 「更多」液态形变菜单，支持按住拖向更多直接滑选）。
/// - iPad / 大屏（regular）：`.sidebarAdaptable` 展开为结构化分组侧边栏。
struct MainTabView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var tabStore = TabStore.shared
    @State private var compactSelection: AppPage = MainTabView.initialPage
    @State private var regularSelection: AppPage = MainTabView.initialPage
    @State private var showingCustomizationSheet = false

    /// DEBUG 联调：`MAGPIE_DEV_TAB=providers` 等直接打开某页用于截图核对。
    private static var initialPage: AppPage {
        #if DEBUG || targetEnvironment(simulator)
        if let raw = ProcessInfo.processInfo.environment["MAGPIE_DEV_TAB"],
           let page = AppPage(rawValue: raw),
           page != .more {
            return page
        }
        #endif
        return .agents
    }

    private static var openMoreOnLaunch: Bool {
        #if DEBUG || targetEnvironment(simulator)
        ProcessInfo.processInfo.environment["MAGPIE_DEV_TAB"] == "more"
        #else
        false
        #endif
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .compact {
                compactTabs
            } else {
                regularTabs
            }
        }
        .sheet(isPresented: $showingCustomizationSheet) {
            TabBarCustomizationSheet()
        }
    }

    // MARK: - iPhone（真原生 UITabBarController + 液态形变「更多」）
    private var compactTabs: some View {
        MagpieCompactShellRepresentable(
            selection: $compactSelection,
            pinnedTabs: tabStore.pinnedTabs,
            unpinnedTabs: tabStore.unpinnedTabs,
            app: app,
            modelContainer: modelContext.container,
            openMoreOnAppear: Self.openMoreOnLaunch,
            onOpenCustomization: {
                showingCustomizationSheet = true
            }
        )
        .ignoresSafeArea()
    }

    // MARK: - iPad / 大屏
    private var regularTabs: some View {
        TabView(selection: $regularSelection) {
            TabSection(String(localized: "工作台")) {
                Tab(value: AppPage.agents) {
                    AgentsView()
                } label: {
                    Label(String(localized: "Agents"), systemImage: "terminal")
                }

                Tab(value: AppPage.sessions) {
                    SessionsView()
                } label: {
                    Label(String(localized: "会话"), systemImage: "bubble.left.and.bubble.right")
                }

                Tab(value: AppPage.library) {
                    LibraryView()
                } label: {
                    Label(String(localized: "知识库"), systemImage: "books.vertical")
                }
            }

            TabSection(String(localized: "模型与路由")) {
                Tab(value: AppPage.providers) {
                    ProvidersView()
                } label: {
                    Label(String(localized: "模型"), systemImage: "key.radiowaves.forward")
                }

                Tab(value: AppPage.routing) {
                    RoutingView()
                } label: {
                    Label(String(localized: "路由"), systemImage: "arrow.triangle.branch")
                }

                Tab(value: AppPage.groups) {
                    GroupsView()
                } label: {
                    Label(String(localized: "路由组"), systemImage: "square.3.layers.3d")
                }

                Tab(value: AppPage.gateway) {
                    GatewayView()
                } label: {
                    Label(String(localized: "网关"), systemImage: "server.rack")
                }
            }

            TabSection(String(localized: "洞察与安全")) {
                Tab(value: AppPage.usage) {
                    UsageView()
                } label: {
                    Label(String(localized: "用量"), systemImage: "chart.bar.xaxis")
                }

                Tab(value: AppPage.masking) {
                    MaskingView()
                } label: {
                    Label(String(localized: "脱敏"), systemImage: "shield.lefthalf.filled")
                }
            }

            TabSection(String(localized: "扩展")) {
                Tab(value: AppPage.plugins) {
                    PluginsView()
                } label: {
                    Label(String(localized: "插件"), systemImage: "puzzlepiece.extension")
                }
            }

            Tab(value: AppPage.settings) {
                SettingsView()
            } label: {
                Label(String(localized: "设置"), systemImage: "gearshape")
            }

            Tab(value: AppPage.about) {
                AboutView()
            } label: {
                Label(String(localized: "关于"), systemImage: "info.circle")
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tint(MagpieTheme.accent)
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}

// MARK: - 底部栏自定义配置 Sheet
struct TabBarCustomizationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = TabStore.shared

    var body: some View {
        NavigationStack {
            List {
                // 实时预览卡片
                Section {
                    VStack(spacing: 12) {
                        Text(String(localized: "实时效果预览"))
                            .font(.caption)
                            .foregroundStyle(MagpieTheme.textMuted)

                        miniPreviewBar
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                }

                // 已固定的标签
                Section {
                    ForEach(store.pinnedTabs) { page in
                        HStack(spacing: 12) {
                            pageIcon(page)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(page.title)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(MagpieTheme.textPrimary)
                                Text(page.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(MagpieTheme.textMuted)
                            }

                            Spacer()

                            if store.pinnedTabs.count > TabStore.minPinned {
                                Button {
                                    MagpieHaptics.light()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                        store.unpinTab(page)
                                    }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(MagpieTheme.red)
                                        .font(.title3)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .onMove { from, to in
                        store.moveTab(fromOffsets: from, toOffset: to)
                    }
                } header: {
                    Text(String(localized: "显示在底部栏（\(store.pinnedTabs.count)/4，可拖动排序）"))
                } footer: {
                    Text(String(localized: "底部栏至少保留 2 个，最多 4 个标签，第 5 个固定为「更多」液态菜单；按住底栏拖向「更多」可直接滑选页面。"))
                }

                // 菜单中的其他标签
                if !store.unpinnedTabs.isEmpty {
                    Section {
                        ForEach(store.unpinnedTabs) { page in
                            HStack(spacing: 12) {
                                pageIcon(page)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(page.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(MagpieTheme.textPrimary)
                                    Text(page.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(MagpieTheme.textMuted)
                                }

                                Spacer()

                                if store.pinnedTabs.count < TabStore.maxPinned {
                                    Button {
                                        MagpieHaptics.light()
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                            store.pinTab(page)
                                        }
                                    } label: {
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundStyle(MagpieTheme.green)
                                            .font(.title3)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    } header: {
                        Text(String(localized: "在「更多」菜单中显示"))
                    } footer: {
                        if store.pinnedTabs.count >= TabStore.maxPinned {
                            Text(String(localized: "底部栏已满（4/4），移除现有标签后可添加新标签。"))
                        }
                    }
                }

                // 恢复默认操作
                Section {
                    Button(role: .destructive) {
                        MagpieHaptics.medium()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            store.resetToDefault()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            Text(String(localized: "恢复默认底部栏"))
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle(String(localized: "自定义底部栏"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    EditButton()
                }
            }
        }
    }

    private func pageIcon(_ page: AppPage) -> some View {
        ZStack {
            Circle()
                .fill(page.primaryColor.opacity(0.18))
                .frame(width: 32, height: 32)

            Circle()
                .stroke(page.primaryColor.opacity(0.25), lineWidth: 0.8)
                .frame(width: 32, height: 32)

            Image(systemName: page.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(page.primaryColor)
        }
    }

    private var miniPreviewBar: some View {
        HStack(spacing: 6) {
            ForEach(store.pinnedTabs) { tab in
                VStack(spacing: 2) {
                    Image(systemName: tab.icon)
                        .font(.system(size: 12))
                    Text(tab.shortTitle)
                        .font(.system(size: 8))
                        .lineLimit(1)
                }
                .foregroundStyle(tab == store.pinnedTabs.first ? MagpieTheme.accent : MagpieTheme.textMuted)
                .frame(maxWidth: .infinity)
            }

            VStack(spacing: 2) {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 12))
                Text(String(localized: "更多"))
                    .font(.system(size: 8))
            }
            .foregroundStyle(MagpieTheme.textMuted)
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.8))
        .frame(maxWidth: 320)
    }
}
