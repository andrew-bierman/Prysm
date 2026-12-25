//
//  SidebarView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI

struct SidebarView: View {
    @Binding var selection: TabSelection?

    var body: some View {
        List(selection: $selection) {
            Section {
                row(for: .chat)
            }

            Section("Configuration") {
                row(for: .assistant)
                row(for: .model)
            }

            Section {
                row(for: .settings)
            }
        }
        .navigationTitle(AppConfig.appName)
#if os(macOS)
        .navigationSplitViewColumnWidth(min: 250, ideal: 280, max: 350)
#endif
        .listStyle(.sidebar)
    }

    private func row(for tab: TabSelection) -> some View {
        NavigationLink(value: tab) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tab.displayName)
                        .font(.body)
                    Text(tab.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: tab.systemImage)
                    .symbolRenderingMode(.multicolor)
            }
        }
    }
}

#Preview {
    SidebarView(selection: .constant(.chat))
}