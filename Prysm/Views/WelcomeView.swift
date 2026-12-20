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
    @State private var currentPage = 0

    var body: some View {
        VStack(spacing: 0) {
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

            HStack(spacing: Spacing.small) {
                ForEach(0..<4, id: \.self) { index in
                    Circle()
                        .fill(index == currentPage ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                }
            }
            .padding(.bottom, Spacing.medium)
#endif

            VStack(spacing: Spacing.medium) {
                if currentPage < 3 {
                    Button {
                        withAnimation {
                            currentPage += 1
                        }
                    } label: {
                        Text("Continue")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button {
                        hasSeenWelcome = true
                        isPresented = false
                    } label: {
                        Text("Skip")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        hasSeenWelcome = true
                        isPresented = false
                    } label: {
                        Text("Get Started")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
            .padding(.horizontal)
            .padding(.bottom)
        }
#if os(macOS)
        .frame(minWidth: 520, minHeight: 560)
#endif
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

    @State private var animate = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: Spacing.xLarge) {
                    Spacer()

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
                    .onAppear {
                        withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                            animate = true
                        }
                    }

                    VStack(spacing: Spacing.medium) {
                        Text(title)
                            .font(.largeTitle)
                            .bold()

                        Text(subtitle)
                            .font(.title3)
                            .foregroundStyle(.secondary)

                        Text(description)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    }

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