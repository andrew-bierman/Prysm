//
//  ModelView.swift
//  Prism
//
//  Model selection and generation options
//

import SwiftUI

struct ModelView: View {
    let modelService: any ModelService
    @Binding var selectedTab: Int

    var body: some View {
        Group {
            switch selectedTab {
            case 1:
                GenerationOptionsView(
                    limits: GenerationLimits(contextSize: modelService.contextSize),
                    showsNavigationTitle: false
                )
            default:
                LanguagesView(availability: { modelService.availability })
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
            .horizontalBarOnly()
        }
        .sensoryFeedback(.selection, trigger: selectedTab)
    }
}

#Preview {
    NavigationStack {
        ModelView(modelService: LiveModelService(), selectedTab: .constant(0))
    }
}
