import SwiftData
import SwiftUI

// MARK: - 多服务器管理
struct ServerSwitcherSheet: View {
    @Query(sort: \Connection.sortOrder) private var connections: [Connection]
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var showingAdd = false
    @State private var editing: Connection?
    @State private var switchingID: UUID?
    @State private var errorMessage: String?

    private var activeConnection: Connection? {
        connections.first { $0.id == app.activeID }
    }

    private var others: [Connection] {
        connections.filter { $0.id != app.activeID }
    }

    var body: some View {
        NavigationStack {
            List {
                if let active = activeConnection {
                    Section {
                        serverRow(active, active: true)
                    } header: {
                        Text(String(localized: "当前服务器"))
                    }
                }

                if !others.isEmpty {
                    Section {
                        ForEach(others) { connection in
                            Button {
                                switchTo(connection)
                            } label: {
                                serverRow(connection, active: false)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    delete(connection)
                                } label: {
                                    Label(String(localized: "删除"), systemImage: "trash")
                                }
                                Button {
                                    editing = connection
                                } label: {
                                    Label(String(localized: "编辑"), systemImage: "pencil")
                                }
                                .tint(MagpieTheme.accent)
                            }
                        }
                    } header: {
                        Text(String(localized: "其他服务器"))
                    }
                }

                Section {
                    Button {
                        showingAdd = true
                    } label: {
                        Label(String(localized: "添加服务器"), systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(MagpieTheme.accent)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(MagpieTheme.red)
                    }
                }
            }
            .navigationTitle(String(localized: "多服务器管理"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .sheet(isPresented: $showingAdd) {
                ConnectionEditView()
            }
            .sheet(item: $editing) { connection in
                ConnectionEditView(editing: connection)
            }
            .overlay {
                if switchingID != nil {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text(String(localized: "正在切换服务器…"))
                            .font(.caption)
                            .foregroundStyle(MagpieTheme.textSecondary)
                    }
                    .padding(18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    private func serverRow(_ connection: Connection, active: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(active ? MagpieTheme.accentSoft : MagpieTheme.pill)
                    .frame(width: 38, height: 38)
                Image(systemName: "server.rack")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(active ? MagpieTheme.accent : MagpieTheme.textMuted)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(connection.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MagpieTheme.textPrimary)
                    if active {
                        MagpieStatusChip(text: String(localized: "已连接"), color: MagpieTheme.green)
                    }
                }
                Text(connection.urlString)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(MagpieTheme.textMuted)
                    .lineLimit(1)
            }

            Spacer()

            if active {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(MagpieTheme.green)
            } else if switchingID == connection.id {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MagpieTheme.textMuted.opacity(0.7))
            }
        }
        .contentShape(Rectangle())
    }

    private func switchTo(_ connection: Connection) {
        guard switchingID == nil else { return }
        switchingID = connection.id
        errorMessage = nil
        Task {
            await app.activate(
                id: connection.id,
                name: connection.name,
                urlString: connection.urlString
            )
            switchingID = nil
            if app.isConnected {
                dismiss()
            } else {
                errorMessage = app.errorMessage ?? String(localized: "无法连接到这个服务器。")
            }
        }
    }

    private func delete(_ connection: Connection) {
        let wasActive = connection.id == app.activeID
        KeychainStore.delete(for: connection.id.uuidString)
        context.delete(connection)
        try? context.save()
        if wasActive {
            app.disconnect()
            dismiss()
        }
    }
}
