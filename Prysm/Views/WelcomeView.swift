//
//  WelcomeView.swift
//  Prism
//
//  Based on Foundation-Models-Framework-Example
//

import SwiftUI

struct WelcomeView: View {
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @Binding var isPresented: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var currentPage = 0

    private let lastPage = 3

    var body: some View {
        NavigationStack {
            pages
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    bottomBar
                }
                .toolbar {
                    if currentPage < lastPage {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Skip", systemImage: "forward.end", action: finish)
                        }
                    }
                }
        }
        .disablesVerticalToolbar()
#if os(macOS)
        .frame(minWidth: 520, minHeight: 560)
#endif
    }

    @ViewBuilder
    private var pages: some View {
#if os(iOS)
        TabView(selection: $currentPage) {
            pagesContent
        }
        .tabViewStyle(.page)
        .indexViewStyle(.page(backgroundDisplayMode: .always))
#else
        Group {
            switch currentPage {
            case 0:
                page0
            case 1:
                page1
            case 2:
                page2
            default:
                page3
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
#endif
    }

    private var bottomBar: some View {
        VStack(spacing: Spacing.medium) {
#if !os(iOS)
            HStack(spacing: Spacing.small) {
                ForEach(0...lastPage, id: \.self) { index in
                    Circle()
                        .fill(index == currentPage ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Page \(currentPage + 1) of \(lastPage + 1)")
#endif

            if currentPage < lastPage {
                Button(action: advance) {
                    Text("Continue")
                        .frame(maxWidth: AdaptiveLayout.controlWidth)
                }
            } else {
                Button(action: finish) {
                    Text("Get Started")
                        .frame(maxWidth: AdaptiveLayout.controlWidth)
                }
            }
        }
        .buttonStyle(.borderedProminent)
        .modifier(ProminentButtonTint())
        .controlSize(.large)
        .padding()
        .frame(maxWidth: .infinity)
    }

    private func advance() {
        withAnimation(reduceMotion ? nil : .default) {
            currentPage += 1
        }
    }

    private func finish() {
        hasSeenWelcome = true
        isPresented = false
    }

    @ViewBuilder
    private var pagesContent: some View {
        page0.tag(0)
        page1.tag(1)
        page2.tag(2)
        page3.tag(3)
    }

    private var page0: some View {
        WelcomePageView(
            title: AppConfig.welcomeTitle,
            subtitle: AppConfig.welcomeSubtitle,
            systemImage: "sparkles",
            description: "Experience the power of on-device AI with privacy and performance at its core.",
            gradient: [.blue, .purple]
        )
    }

    private var page1: some View {
        WelcomePageView(
            title: "Smart Conversations",
            subtitle: "Chat naturally with advanced AI",
            systemImage: "bubble.left.and.bubble.right",
            description: "Have meaningful conversations, ask questions, and get intelligent responses instantly.",
            gradient: [.purple, .pink]
        )
    }

    private var page2: some View {
        WelcomePageView(
            title: "Creative Tools",
            subtitle: "Generate content with structure",
            systemImage: "wand.and.stars",
            description: "Create recipes, stories, emails, and more with our specialized generation tools.",
            gradient: [.pink, .orange]
        )
    }

    private var page3: some View {
        WelcomePageView(
            title: "Privacy First",
            subtitle: "Your data stays on your device",
            systemImage: "lock.shield",
            description: "All processing happens locally. Your conversations never leave your device.",
            gradient: [.green, .blue]
        )
    }
}

struct WelcomePageView: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let description: String
    let gradient: [Color]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: Spacing.xLarge) {
                    Spacer()

                    TwoColumnReflow(spacing: Spacing.xLarge) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: gradient.map { $0.opacity(0.3) },
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 200, height: 200)
                                .blur(radius: 20)
                                .scaleEffect(animate ? 1.1 : 0.9)

                            Image(systemName: systemImage)
                                .font(.system(size: 80))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: gradient,
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .scaleEffect(animate ? 1.0 : 0.95)
                        }
                        .accessibilityHidden(true)
                        .onAppear {
                            guard !reduceMotion else { return }
                            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                                animate = true
                            }
                        }
                        .reflowColumn(.leading)

                        VStack(spacing: Spacing.medium) {
                            Text(title)
                                .font(.largeTitle)
                                .multilineTextAlignment(.center)
                                .bold()

                            Text(subtitle)
                                .font(.title3)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondaryText)

                            Text(description)
                                .font(.body)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondaryText)
                                .padding(.horizontal)
                        }
                        // Wrap in a narrow column instead of truncating.
                        .fixedSize(horizontal: false, vertical: true)
                        .reflowColumn(.trailing)
                    }
                    .centeredColumn()

                    Spacer()
                    Spacer()
                }
                .padding()
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

#Preview {
    WelcomeView(isPresented: .constant(true))
}
