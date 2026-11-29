import SwiftUI

/// 为单个 Key 配置独立的余额查询凭证（`POST /api/keys/balance`）。
struct KeyBalanceAuthSheet: View {
    let keyItem: ProviderDTO.KeyItemDTO
    let onSave: (_ user: String, _ token: String, _ clear: Bool) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var userDraft = ""
    @State private var tokenDraft = ""
    @State private var isWorking = false
    @State private var primed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "用户 ID（例如 New-Api-User）"), text: $userDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField(
                        keyItem.balanceAuth?.token == true
                            ? String(localized: "访问令牌（已保存，留空保持）")
                            : String(localized: "访问令牌（Access Token）"),
                        text: $tokenDraft
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                } header: {
                    Text(keyItem.displayName)
                } footer: {
                    Text(String(localized: "覆盖 Provider 默认的余额查询凭证，以便各自读取不同账号的余额；已保存的令牌不会明文回传。"))
                }

                if keyItem.balanceAuth?.token == true || !(keyItem.balanceAuth?.user ?? "").isEmpty {
                    Section {
                        Button(role: .destructive) {
                            submit(clear: true)
                        } label: {
                            Text(String(localized: "清除此 Key 的独立凭证"))
                        }
                        .disabled(isWorking)
                    }
                }
            }
            .navigationTitle(String(localized: "Key 余额认证"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        submit(clear: false)
                    } label: {
                        if isWorking { ProgressView().controlSize(.small) }
                        else { Text(String(localized: "保存")).fontWeight(.semibold) }
                    }
                    .disabled(isWorking)
                }
            }
            .onAppear {
                guard !primed else { return }
                primed = true
                userDraft = keyItem.balanceAuth?.user ?? ""
            }
        }
        .presentationDetents([.medium])
    }

    private func submit(clear: Bool) {
        isWorking = true
        let user = userDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = tokenDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let ok = await onSave(clear ? "" : user, clear ? "" : token, clear)
            isWorking = false
            if ok { dismiss() }
        }
    }
}

/// 按 Agent 固定此 Provider 的默认账号 / Key（`POST /api/provider/agentaccount`）。
struct AgentAccountBindingSheet: View {
    let provider: ProviderDTO
    @Bindable var viewModel: ProvidersViewModel
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private var accountChoices: [(id: String, label: String)] {
        if let keys = provider.keyList, !keys.isEmpty {
            return keys.map { ($0.id, $0.displayName) }
        }
        let logins = provider.accountLogins
        return logins.map { ($0, $0) }
    }

    var body: some View {
        NavigationStack {
            List {
                let choices = provider.agentChoices ?? []
                if choices.isEmpty || accountChoices.isEmpty {
                    Text(String(localized: "当前没有可绑定的 Agent 或多账号选项。"))
                        .font(.caption)
                        .foregroundStyle(MagpieTheme.textMuted)
                } else {
                    ForEach(choices) { agent in
                        let current = provider.agentAccounts?[agent.id] ?? ""
                        HStack {
                            MagpieIconView(icon: agent.id, name: agent.name, size: 24, cornerRadius: 6)
                            Text(agent.name)
                                .font(.subheadline)
                            Spacer()
                            Picker("", selection: Binding(
                                get: { current },
                                set: { next in
                                    guard let client = app.client else { return }
                                    Task {
                                        await viewModel.setAgentAccount(
                                            client: client,
                                            id: provider.id,
                                            agent: agent.id,
                                            account: next
                                        )
                                    }
                                }
                            )) {
                                Text(String(localized: "跟随默认")).tag("")
                                ForEach(accountChoices, id: \.id) { acc in
                                    Text(acc.label).tag(acc.id)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                        }
                    }
                }
            }
            .navigationTitle(String(localized: "按 Agent 固定账号"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// 管理可访问此 Provider 的 Gateway Key（`GET/POST /api/provider-keys`）。
struct ProviderGatewayKeysSheet: View {
    let provider: ProviderDTO
    @Bindable var viewModel: ProvidersViewModel
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var keys: [ProviderGatewayKeyDTO] = []
    @State private var selected: Set<String> = []
    @State private var initialSelected: Set<String> = []
    @State private var isLoading = true
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            List {
                if isLoading {
                    ProgressView(String(localized: "读取网关密钥…"))
                        .frame(maxWidth: .infinity)
                } else if keys.isEmpty {
                    Text(String(localized: "当前没有可分配的 Gateway Key。"))
                        .font(.caption)
                        .foregroundStyle(MagpieTheme.textMuted)
                } else {
                    ForEach(keys) { item in
                        let isChecked = selected.contains(item.id)
                        Button {
                            guard item.only != true else { return }
                            if selected.contains(item.id) {
                                selected.remove(item.id)
                            } else {
                                selected.insert(item.id)
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: (isChecked || item.only == true) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(
                                        item.only == true
                                            ? MagpieTheme.textMuted
                                            : (isChecked ? MagpieTheme.accent : MagpieTheme.textMuted.opacity(0.5))
                                    )
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.name.isEmpty ? item.id : item.name)
                                            .foregroundStyle(MagpieTheme.textPrimary)
                                        if item.off == true {
                                            MagpieStatusChip(text: String(localized: "已停用"), color: MagpieTheme.amber)
                                        }
                                        if item.only == true {
                                            MagpieStatusChip(text: String(localized: "唯一来源"), color: MagpieTheme.cyan)
                                        }
                                    }
                                    if let via = item.via, !via.isEmpty {
                                        Text(String(localized: "经规则：\(via.joined(separator: ", "))"))
                                            .font(.caption2)
                                            .foregroundStyle(MagpieTheme.textMuted)
                                    } else if !item.reach.isEmpty {
                                        Text(item.reach)
                                            .font(.caption2)
                                            .foregroundStyle(MagpieTheme.textMuted)
                                    }
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(item.only == true)
                    }
                }
            }
            .navigationTitle(String(localized: "网关密钥访问范围"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        if isSaving { ProgressView().controlSize(.small) }
                        else { Text(String(localized: "保存")).fontWeight(.semibold) }
                    }
                    .disabled(isLoading || isSaving)
                }
            }
            .task {
                guard let client = app.client else { return }
                let loaded = await viewModel.loadProviderGatewayKeys(client: client, providerID: provider.id) ?? []
                keys = loaded
                let activeIDs = Set(loaded.filter { $0.reach != "none" }.map(\.id))
                selected = activeIDs
                initialSelected = activeIDs
                isLoading = false
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let client = app.client else { return }
        let add = Array(selected.subtracting(initialSelected)).sorted()
        let remove = Array(initialSelected.subtracting(selected)).filter { id in
            keys.first(where: { $0.id == id })?.only != true
        }.sorted()
        if add.isEmpty && remove.isEmpty {
            dismiss()
            return
        }
        isSaving = true
        Task {
            let ok = await viewModel.updateProviderGatewayKeys(client: client, providerID: provider.id, add: add, remove: remove)
            isSaving = false
            if ok { dismiss() }
        }
    }
}

/// 后台隐藏运行的 Claude Code 桥接进程与实时终端画面（`GET /api/claude/screens`）。
struct ClaudeScreensSheet: View {
    @Bindable var viewModel: ProvidersViewModel
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var snapshot: ClaudeRunsDTO?
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let snapshot {
                        HStack(spacing: 10) {
                            MagpieStatusChip(text: String(localized: "运行中 \(snapshot.runs.count)"), color: MagpieTheme.green)
                            if let live = snapshot.live {
                                MagpieStatusChip(text: String(localized: "总进程 \(live)"), color: MagpieTheme.cyan)
                            }
                            if let most = snapshot.most, most > 0 {
                                MagpieStatusChip(text: String(localized: "并发上限 \(most)"), color: MagpieTheme.amber)
                            }
                            Spacer()
                        }

                        if let why = snapshot.mostWhy, !why.isEmpty {
                            Text(why)
                                .font(.caption2)
                                .foregroundStyle(MagpieTheme.textMuted)
                        }

                        if snapshot.runs.isEmpty {
                            Text(String(localized: "当前没有正在后台运行的 Claude Code 桥接进程。"))
                                .font(.caption)
                                .foregroundStyle(MagpieTheme.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .magpieCard()
                        } else {
                            ForEach(snapshot.runs) { run in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Text("PID \(run.pid)")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(MagpieTheme.accent)
                                        MagpieStatusChip(text: run.state, color: run.state == "answering" ? MagpieTheme.green : MagpieTheme.amber)
                                        if let account = run.account, !account.isEmpty {
                                            Text(account)
                                                .font(.caption2)
                                                .foregroundStyle(MagpieTheme.textMuted)
                                        }
                                        Spacer()
                                        if let rss = run.rss, rss > 0 {
                                            Text(ByteCountFormatter.string(fromByteCount: rss, countStyle: .memory))
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(MagpieTheme.textMuted)
                                        }
                                    }

                                    Text(run.model)
                                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(MagpieTheme.textPrimary)

                                    if let screen = run.screen, !screen.isEmpty {
                                        Text(screen.joined(separator: "\n"))
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(MagpieTheme.textPrimary)
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(10)
                                            .background(MagpieTheme.cardSecondary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    } else if let why = run.screenWhy, !why.isEmpty {
                                        Text(why)
                                            .font(.caption2)
                                            .foregroundStyle(MagpieTheme.textMuted)
                                    }
                                }
                                .magpieCard()
                            }
                        }
                    } else if isLoading {
                        ProgressView(String(localized: "读取 Claude 运行画面…"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    } else {
                        Text(String(localized: "未能获取 Claude 运行信息。"))
                            .font(.caption)
                            .foregroundStyle(MagpieTheme.textMuted)
                            .frame(maxWidth: .infinity)
                            .magpieCard()
                    }
                }
                .padding(16)
            }
            .magpiePageBackground()
            .navigationTitle(String(localized: "Claude 运行画面"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(isLoading)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .task { reload() }
        }
    }

    private func reload() {
        guard let client = app.client else { return }
        isLoading = true
        Task {
            snapshot = await viewModel.loadClaudeScreens(client: client)
            isLoading = false
        }
    }
}
