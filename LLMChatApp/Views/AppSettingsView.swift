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
        var onClose: () -> Void

        @State private var selection: SettingsSection = .dashboard
        @Namespace private var sidebarSelection

        var body: some View {
            HStack(spacing: 0) {
                sidebar
                divider
                contentArea
            }
            .frame(minWidth: 900, minHeight: 680)
            .background(Color(nsColor: .windowBackgroundColor))
            .onExitCommand { onClose() }
        }

        // MARK: Sidebar (LLMServerPlus SidebarViews style)

        private var sidebar: some View {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    onClose()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.semibold))
                        Text("Back to Chat")
                            .font(.subheadline)
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
                .accessibilityIdentifier("settings.back")
                .padding(.bottom, 14)

                Text("Settings")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 14)

                VStack(spacing: 2) {
                    ForEach(SettingsSection.allCases) { section in
                        SidebarItemView(
                            section: section,
                            isSelected: selection == section,
                            namespace: sidebarSelection
                        ) {
                            withAnimation(.easeOut(duration: 0.2)) {
                                selection = section
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.top, 20)
            .padding(.bottom, 16)
            .padding(.horizontal, 12)
            .frame(width: 220)
            .background(Color(nsColor: .windowBackgroundColor))
        }

        private var divider: some View {
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)
                .ignoresSafeArea(edges: .top)
        }

        private var contentArea: some View {
            VStack(alignment: .leading, spacing: 0) {
                SettingsHeader(title: selection.title, description: selection.subtitle)

                switch selection {
                case .dashboard:
                    DashboardSettingsView { selection = $0 }
                        .pageInsets()
                case .providers:
                    ProvidersSettingsView()
                        .pageInsets()
                case .mcp:
                    MCPServersSettingsView()
                        .pageInsets()
                case .insights:
                    UsageView()
                case .prompts:
                    PromptLibraryView()
                        .pageInsets()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    // MARK: - Sidebar Item (LLMServerPlus SidebarItemView)

    struct SidebarItemView: View {
        let section: SettingsSection
        let isSelected: Bool
        let namespace: Namespace.ID
        let action: () -> Void

        @State private var isHovering = false

        var body: some View {
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: section.systemImage)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                        .frame(width: 24)

                    Text(section.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular, design: .rounded))
                        .foregroundStyle(isSelected ? .primary : .secondary)

                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    ZStack {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.accentColor.opacity(0.12))
                                .matchedGeometryEffect(id: "settings_selection", in: namespace)
                        } else if isHovering {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.primary.opacity(0.04))
                        }
                    }
                )
                .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.15)) {
                    isHovering = hovering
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

    // MARK: - Page Insets (LLMServerPlus page wrappers)

    extension View {
        func pageInsets() -> some View {
            padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Dashboard

    struct DashboardSettingsView: View {
        @Environment(AppState.self) private var appState
        let onNavigate: (SettingsSection) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 24) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    DashboardStatCard(
                        icon: "cloud.fill", iconColor: .purple,
                        count: appState.providerProfiles.count, label: "Providers",
                        healthState: providerHealth
                    ) {
                        onNavigate(.providers)
                    }
                    DashboardStatCard(
                        icon: "wrench.and.screwdriver.fill", iconColor: .orange,
                        count: appState.configuredMCPServers.count, label: "MCP Servers",
                        healthState: nil
                    ) {
                        onNavigate(.mcp)
                    }
                    DashboardStatCard(
                        icon: "cpu.fill", iconColor: .blue,
                        count: appState.availableModels.count, label: "Models",
                        healthState: nil
                    ) {
                        onNavigate(.providers)
                    }
                    DashboardStatCard(
                        icon: "bubble.left.and.bubble.right.fill", iconColor: .teal,
                        count: appState.conversationStore.conversations.count, label: "Conversations",
                        healthState: nil,
                        onTap: nil
                    )
                }
            }
        }

        private var providerHealth: ServiceIndicatorState? {
            guard !appState.providerProfiles.isEmpty else { return nil }
            return appState.providerHealthForActiveProfile == false ? .unhealthy : .healthy
        }
    }

    /// LLMServerPlus DashboardStatCard (ported verbatim).
    struct DashboardStatCard: View {
        let icon: String
        let iconColor: Color
        let count: Int
        let label: String
        var healthState: ServiceIndicatorState?
        var onTap: (() -> Void)?
        @State private var hovered = false

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(iconColor)
                    Text("\(count)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                }
                HStack(spacing: 6) {
                    Text(label)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    if onTap != nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background {
                InputSurface(cornerRadius: 14)
                if hovered, onTap != nil {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                }
            }
            .overlay(alignment: .topTrailing) {
                if let state = healthState {
                    ServiceDot(state: state)
                        .padding(10)
                }
            }
            .onHover { hovered = onTap != nil ? $0 : false }
            .onTapGesture { onTap?() }
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .animation(.easeOut(duration: 0.12), value: hovered)
        }
    }
#endif
