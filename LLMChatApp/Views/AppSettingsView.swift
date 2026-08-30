#if os(macOS)
    import AppKit
    import LLMChatKit
    import SwiftUI

    // MARK: - App Settings Window

    /// macOS Settings window with an LLMServerPlus-style sidebar: Dashboard,
    /// Providers, MCP, Insights, and Prompt Library. Chat-scoped configuration
    /// lives in the main window's inspector instead.
    struct AppSettingsView: View {
        @Environment(AppState.self) private var appState

        @State private var selection: SettingsSection = .dashboard

        var body: some View {
            HStack(spacing: 0) {
                sidebar
                Divider()
                content
            }
            .frame(minWidth: 860, minHeight: 600)
            .background(Color(NSColor.windowBackgroundColor))
        }

        private var sidebar: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Settings")
                        .font(.title2.bold())
                        .padding(.bottom, 12)

                    ForEach(SettingsSection.allCases) { section in
                        Button {
                            selection = section
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: section.systemImage)
                                    .frame(width: 20)
                                Text(section.title)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .foregroundStyle(selection == section ? Color.accentColor : Color.primary)
                            .background {
                                if selection == section {
                                    RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.button, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.12))
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()
                }
                .padding(14)
            }
            .frame(width: 200)
        }

        private var content: some View {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        SettingsDetailHeader(title: selection.title, subtitle: selection.subtitle)
                        switch selection {
                        case .dashboard:
                            DashboardSettingsView { selection = $0 }
                        case .providers:
                            ProvidersSettingsView()
                        case .mcp:
                            MCPServersSettingsView()
                        case .insights:
                            UsageView()
                        case .prompts:
                            PromptLibraryView()
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: - Sections

    enum SettingsSection: String, CaseIterable, Identifiable {
        case dashboard
        case providers
        case mcp
        case insights
        case prompts

        var id: String {
            rawValue
        }

        var title: String {
            switch self {
            case .dashboard: "Dashboard"
            case .providers: "Providers"
            case .mcp: "MCP Servers"
            case .insights: "Insights"
            case .prompts: "Prompt Library"
            }
        }

        var systemImage: String {
            switch self {
            case .dashboard: "gauge"
            case .providers: "cloud"
            case .mcp: "wrench.and.screwdriver"
            case .insights: "chart.bar"
            case .prompts: "text.book.closed"
            }
        }

        var subtitle: String {
            switch self {
            case .dashboard: "Provider, tool, and model overview."
            case .providers: "Configure connections and API keys."
            case .mcp: "Reusable MCP servers, enabled per conversation."
            case .insights: "Token usage across your conversations."
            case .prompts: "Reusable prompt templates."
            }
        }
    }

    // MARK: - Dashboard

    struct DashboardSettingsView: View {
        @Environment(AppState.self) private var appState
        let onNavigate: (SettingsSection) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 14) {
                SettingsSectionLabel(title: "Overview")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    DashboardStatCard(
                        title: "Providers",
                        value: "\(appState.providerProfiles.count)",
                        systemImage: "cloud",
                        tint: .blue,
                        health: appState.providerHealthForActiveProfile
                    ) {
                        onNavigate(.providers)
                    }
                    DashboardStatCard(
                        title: "MCP Servers",
                        value: "\(appState.configuredMCPServers.count)",
                        systemImage: "wrench.and.screwdriver",
                        tint: .purple,
                        health: nil
                    ) {
                        onNavigate(.mcp)
                    }
                    DashboardStatCard(
                        title: "Models Available",
                        value: "\(appState.availableModels.count)",
                        systemImage: "cpu",
                        tint: .orange,
                        health: appState.providerHealthForActiveProfile
                    ) {
                        onNavigate(.providers)
                    }
                    DashboardStatCard(
                        title: "Conversations",
                        value: "\(appState.conversationStore.conversations.count)",
                        systemImage: "bubble.left.and.bubble.right",
                        tint: .green,
                        health: nil,
                        action: nil
                    )
                }
            }
        }
    }

    struct DashboardStatCard: View {
        let title: String
        let value: String
        let systemImage: String
        let tint: Color
        let health: Bool?
        var action: (() -> Void)?

        var body: some View {
            if let action {
                Button(action: action) { cardContent }
                    .buttonStyle(.plain)
            } else {
                cardContent
            }
        }

        private var cardContent: some View {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.12), in: .rect(cornerRadius: DesignTokens.CornerRadius.button))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.system(.title3, design: .rounded).bold())
                        .monospacedDigit()
                }

                Spacer()

                if let health {
                    Circle()
                        .fill(health ? Color.green : Color.red)
                        .frame(width: 7, height: 7)
                } else if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(12)
            .glassSurface()
            .contentShape(Rectangle())
        }
    }
#endif
