//
//  ModelView.swift
//  Prism
//
//  Model selection and generation options
//

import SwiftUI

struct ModelView: View {
    @Binding var selectedTab: Int

    var body: some View {
        Group {
            switch selectedTab {
            case 1:
                GenerationOptionsView(showsNavigationTitle: false)
            default:
                LanguagesView()
            }
        }
        .navigationTitle("Model")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Model Configuration", selection: $selectedTab) {
                    Text("Models").tag(0)
                    Text("Parameters").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }
}

#Preview {
    NavigationStack {
        ModelView(selectedTab: .constant(0))
    }
}
