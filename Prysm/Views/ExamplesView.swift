//
//  ExamplesView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import Foundation
import SwiftUI
import FoundationModels

struct ExamplesView: View {
    let viewModel: ContentViewModel
    @Binding var selectedExample: ExampleType?
    @Environment(SheetDrafts.self) private var drafts

    var body: some View {
        List {
            Section {
                ForEach(ExampleType.allCases) { example in
                    Button {
                        // Reset here, not when the sheet appears: it appears again after a fold.
                        drafts.examplePrompt = ""
                        viewModel.clearResults()
                        selectedExample = example
                    } label: {
                        ExampleRow(example: example)
                            .equatable()
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Explore AI Capabilities")
                    .textCase(nil)
                    .foregroundStyle(.secondaryText)
            } footer: {
                Text("Try these examples to see what \(AppConfig.appName) can do")
                    .foregroundStyle(.secondaryText)
            }
        }
        .readableFormWidth()
        .sheet(item: $selectedExample) { example in
            ExampleDetailView(exampleType: example, viewModel: viewModel, prompt: Bindable(drafts).examplePrompt)
        }
    }
}

struct ExampleRow: View, Equatable {
    let example: ExampleType

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(example.title)
                    .font(.headline)
                Text(example.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }
        } icon: {
            Image(systemName: example.icon)
                .foregroundStyle(example.accentColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct ExampleDetailView: View {
    let exampleType: ExampleType
    let viewModel: ContentViewModel
    @Binding var prompt: String
    @State private var generationTask: Task<Void, Never>?
    @State private var didCopyResult = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var promptSelectionTrigger = 0
    @Environment(\.dismiss) private var dismiss

    private var hasPromptText: Bool {
        prompt.contains { !$0.isWhitespace && !$0.isNewline }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Prompt", text: $prompt, prompt: placeholder, axis: .vertical)
                        .labelsHidden()
                        .lineLimit(3...6)

                    if !viewModel.isLoading {
                        ScrollView(.horizontal, showsIndicators: false) {
                            PrysmGlassContainer(spacing: Spacing.small) {
                                HStack(spacing: Spacing.small) {
                                    ForEach(exampleType.samplePrompts, id: \.self) { suggestion in
                                        Button {
                                            prompt = suggestion
                                            promptSelectionTrigger += 1
                                        } label: {
                                            Text(suggestion)
                                                .font(.caption)
                                                .lineLimit(1)
                                                .padding(.horizontal, Spacing.medium)
                                                .padding(.vertical, Spacing.small)
                                                .frame(minHeight: 36)
                                                .contentShape(Capsule())
                                                .prysmGlassSurface(cornerRadius: CornerRadius.pill, interactive: true)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(generationTask != nil)
                                        .accessibilityHint("Fills the prompt with this example")
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .sensoryFeedback(.selection, trigger: promptSelectionTrigger)
                        .accessibilityLabel("Suggested prompts")
                    }

                    Button {
                        guard generationTask == nil else { return }
                        generationTask = Task { @MainActor in
                            defer { generationTask = nil }
                            await generateContent()
                        }
                    } label: {
                        Label("Generate", systemImage: "sparkles")
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!hasPromptText || viewModel.isLoading || generationTask != nil)
                } header: {
                    HStack {
                        Text("What would you like?")
                            .textCase(nil)
                            .foregroundStyle(.secondaryText)
                        Spacer()
                        if hasPromptText && !viewModel.isLoading && generationTask == nil {
                            Button("Clear") {
                                prompt = ""
                            }
                            .font(.caption)
                            .textCase(nil)
                            .buttonStyle(.borderless)
                        }
                    }
                }

                if viewModel.isLoading {
                    Section {
                        HStack(spacing: Spacing.small) {
                            ProgressView()
                            Text("Generating...")
                                .foregroundStyle(.secondaryText)
                            Spacer()
                            Button("Cancel", role: .cancel) {
                                generationTask?.cancel()
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                if let error = viewModel.errorMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.destructiveText)
                    }
                }

                if viewModel.lastGeneratedContent != nil {
                    Section {
                        resultView

                        if let markdown = viewModel.formattedResultMarkdown {
                            Button {
                                copyResult(markdown)
                            } label: {
                                Label(
                                    didCopyResult ? "Copied" : "Copy Result",
                                    systemImage: didCopyResult ? "checkmark" : "doc.on.doc"
                                )
                            }
                            .sensoryFeedback(.success, trigger: didCopyResult)

                            ShareLink(item: markdown, subject: Text(exampleType.title)) {
                                Label("Share Result", systemImage: "square.and.arrow.up")
                            }
                        }
                    } header: {
                        Text("Result")
                            .textCase(nil)
                            .foregroundStyle(.secondaryText)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(exampleType.title)
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") {
                        generationTask?.cancel()
                        dismiss()
                    }
                }
            }
        }
        .disablesVerticalToolbar()
#if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
#endif
        .onDisappear {
            // Covers interactive sheet dismissal as well as the Close button.
            generationTask?.cancel()
            copyFeedbackTask?.cancel()
        }
    }

    private func copyResult(_ markdown: String) {
        Pasteboard.copy(markdown)
        didCopyResult = true
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            didCopyResult = false
        }
    }

    /// The system's placeholder color is too faint to read easily.
    private var placeholder: Text {
        Text(exampleType.placeholderText).foregroundStyle(.secondaryText)
    }

    @ViewBuilder
    private var resultView: some View {
        Group {
            if let recipe = viewModel.generatedRecipe {
                RecipeResultView(recipe: recipe).equatable()
            } else if let book = viewModel.generatedBook {
                BookResultView(book: book).equatable()
            } else if let itinerary = viewModel.generatedItinerary {
                TravelResultView(itinerary: itinerary).equatable()
            } else if let story = viewModel.generatedStory {
                StoryResultView(story: story).equatable()
            } else if let business = viewModel.generatedBusiness {
                BusinessResultView(business: business).equatable()
            } else if let email = viewModel.generatedEmail {
                EmailResultView(email: email).equatable()
            } else if let review = viewModel.generatedReview {
                ReviewResultView(review: review).equatable()
            } else if let text = viewModel.lastGeneratedContent as? String {
                Text(text)
            }
        }
        .textSelection(.enabled)
    }

    private func generateContent() async {
        switch exampleType {
        case .recipes:
            await viewModel.generateRecipe(prompt: prompt)
        case .bookRecommendations:
            await viewModel.generateBookRecommendation(prompt: prompt)
        case .travelPlanning:
            await viewModel.generateTravelItinerary(prompt: prompt)
        case .creativeWriting:
            await viewModel.generateStory(prompt: prompt)
        case .businessIdeas:
            await viewModel.generateBusinessIdea(prompt: prompt)
        case .emailDrafts:
            await viewModel.generateEmail(prompt: prompt)
        case .productReviews:
            await viewModel.generateProductReview(prompt: prompt)
        case .quickChat:
            _ = await viewModel.generateQuickResponse(prompt: prompt)
        }
    }
}

// MARK: - Result Views

struct RecipeResultView: View, Equatable {
    let recipe: Recipe

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.recipe == rhs.recipe
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text(recipe.name)
                .font(.title2)
                .bold()

            HStack {
                Label("\(recipe.prepTimeMinutes) min", systemImage: "clock")
                Label("\(recipe.servings) servings", systemImage: "person.2")
                Label(recipe.difficulty.rawValue.capitalized, systemImage: "star")
            }
            .font(.caption)
            .foregroundStyle(.secondaryText)

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Ingredients")
                    .font(.headline)
                ForEach(recipe.ingredients, id: \.self) { ingredient in
                    Text("• \(ingredient)")
                        .font(.body)
                }
            }

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Instructions")
                    .font(.headline)
                ForEach(Array(recipe.instructions.enumerated()), id: \.offset) { index, instruction in
                    Text("\(index + 1). \(instruction)")
                        .font(.body)
                }
            }
        }
        .padding(.vertical, Spacing.xSmall)
    }
}

struct BookResultView: View, Equatable {
    let book: BookRecommendation

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.book == rhs.book
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text(book.title)
                .font(.title2)
                .bold()

            Text("by \(book.author)")
                .font(.subheadline)
                .foregroundStyle(.secondaryText)

            Label(book.genre.rawValue.capitalized, systemImage: "bookmark")
                .font(.caption)

            Text(book.description)
                .font(.body)

            Text("Why this book?")
                .font(.headline)
            Text(book.recommendation)
                .font(.body)
        }
        .padding(.vertical, Spacing.xSmall)
    }
}

struct TravelResultView: View, Equatable {
    let itinerary: TravelItinerary

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.itinerary == rhs.itinerary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text("\(itinerary.destination)")
                .font(.title2)
                .bold()

            HStack {
                Label("\(itinerary.duration) days", systemImage: "calendar")
                Label(itinerary.budget.rawValue.capitalized, systemImage: "dollarsign.circle")
            }
            .font(.caption)
            .foregroundStyle(.secondaryText)

            ForEach(itinerary.activities, id: \.day) { dayPlan in
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Day \(dayPlan.day)")
                        .font(.headline)
                    Text("Morning: \(dayPlan.morning)")
                    Text("Afternoon: \(dayPlan.afternoon)")
                    Text("Evening: \(dayPlan.evening)")
                }
                .font(.body)
            }

            if !itinerary.accommodations.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Recommended Accommodations")
                        .font(.headline)
                    ForEach(itinerary.accommodations, id: \.self) { place in
                        Text("• \(place)")
                    }
                }
            }
        }
        .padding(.vertical, Spacing.xSmall)
    }
}

struct StoryResultView: View, Equatable {
    let story: StoryOutline

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.story == rhs.story
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text(story.title)
                .font(.title2)
                .bold()

            Label(story.genre.rawValue.capitalized, systemImage: "book.closed")
                .font(.caption)
                .foregroundStyle(.secondaryText)

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Protagonist")
                    .font(.headline)
                Text(story.protagonist)
            }

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Setting")
                    .font(.headline)
                Text(story.setting)
            }

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Conflict")
                    .font(.headline)
                Text(story.conflict)
            }

            if !story.themes.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text("Themes")
                        .font(.headline)
                    ForEach(story.themes, id: \.self) { theme in
                        Text("• \(theme)")
                    }
                }
            }
        }
        .padding(.vertical, Spacing.xSmall)
    }
}

struct BusinessResultView: View, Equatable {
    let business: BusinessIdea

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.business == rhs.business
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text(business.name)
                .font(.title2)
                .bold()

            Text(business.description)
                .font(.body)

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Target Market")
                    .font(.headline)
                Text(business.targetMarket)
            }

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Revenue Model")
                    .font(.headline)
                Text(business.revenueModel)
            }

            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Startup Cost")
                    .font(.headline)
                Text(business.estimatedStartupCost)
            }

            if !business.advantages.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text("Key Advantages")
                        .font(.headline)
                    ForEach(business.advantages, id: \.self) { advantage in
                        Text("• \(advantage)")
                    }
                }
            }

            if let timeline = business.timeline {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text("Timeline")
                        .font(.headline)
                    Text(timeline)
                }
            }
        }
        .padding(.vertical, Spacing.xSmall)
    }
}

struct EmailResultView: View, Equatable {
    let email: EmailDraft

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.email == rhs.email
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack {
                Text("Subject:")
                    .font(.headline)
                Text(email.subject)
            }

            Divider()

            Text(email.greeting)
                .font(.body)

            Text(email.body)
                .font(.body)
                .padding(.vertical, Spacing.small)

            Text(email.closing)
                .font(.body)

            Label("Tone: \(email.tone.rawValue.capitalized)", systemImage: "text.bubble")
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
        .padding(.vertical, Spacing.xSmall)
    }
}

struct ReviewResultView: View, Equatable {
    let review: ProductReview

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.review == rhs.review
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack {
                Text(review.productName)
                    .font(.title2)
                    .bold()
                Spacer()
                HStack(spacing: Spacing.xSmall / 2) {
                    ForEach(1...5, id: \.self) { star in
                        Image(systemName: star <= review.rating ? "star.fill" : "star")
                            .foregroundStyle(.ratingStar)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(review.rating) out of 5 stars")
            }

            Text(review.reviewText)
                .font(.body)

            if !review.pros.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Label("Pros", systemImage: "plus.circle.fill")
                        .font(.headline)
                        .foregroundStyle(.positiveText)
                    ForEach(review.pros, id: \.self) { pro in
                        Text("• \(pro)")
                    }
                }
            }

            if !review.cons.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Label("Cons", systemImage: "minus.circle.fill")
                        .font(.headline)
                        .foregroundStyle(.destructiveText)
                    ForEach(review.cons, id: \.self) { con in
                        Text("• \(con)")
                    }
                }
            }

            HStack {
                Image(systemName: review.wouldRecommend ? "checkmark.circle.fill" : "xmark.circle")
                    .foregroundStyle(review.wouldRecommend ? AnyShapeStyle(.positiveText) : AnyShapeStyle(.destructiveText))
                Text(review.wouldRecommend ? "Would Recommend" : "Would Not Recommend")
                    .font(.caption)
                    .bold()
            }
        }
        .padding(.vertical, Spacing.xSmall)
    }
}

#Preview {
    NavigationStack {
        ExamplesView(viewModel: ContentViewModel(), selectedExample: .constant(nil))
    }
    .environment(SheetDrafts())
}