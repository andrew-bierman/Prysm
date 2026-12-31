//
//  ScreenshotSeed.swift
//  Prysm
//
//  Sample chats for App Store screenshots (Scripts/capture_screenshots.sh)
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif

#if DEBUG
/// Demo content for App Store screenshots. `-screenshotScene <name>` fills a
/// store of its own, never the user's, and opens the scene's chat.
enum ScreenshotSeed {

    enum Scene: String {
        case trip, recipe, email, examples, history, tone
    }

    static var scene: Scene? {
        UserDefaults.standard.string(forKey: "screenshotScene").flatMap(Scene.init(rawValue:))
    }

    private struct Chat {
        let title: String
        let daysAgo: Int
        let hour: Int
        let minute: Int
        let exchanges: [(prompt: String, response: String)]
        var earlierOnPad: [(prompt: String, response: String)] = []
    }

    private static var isPad: Bool {
#if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
#else
        false
#endif
    }

    /// Set for every scene, so that none inherits what an earlier one saved.
    private static func applySettings(for scene: Scene) {
        let friendly = InstructionTemplate.presets.first { $0.name == "Friendly" }
        let defaults = UserDefaults.standard
        defaults.set(scene == .tone, forKey: "useCustomInstructions")
        defaults.set(scene == .tone ? friendly?.instructions ?? "" : "", forKey: "customInstructions")
        defaults.set("system", forKey: "fontSize")
    }

    static func library(for scene: Scene) -> ChatLibrary {
        applySettings(for: scene)
        let directory = URL.applicationSupportDirectory.appending(path: "ScreenshotChats", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: directory)
        let store = ConversationStore(directory: directory)
        let openIndex = switch scene {
        case .recipe: 1
        case .email: 2
        default: 0
        }
        for (index, chat) in chats.enumerated() {
            let stored = storedChat(chat, index: index)
            _ = store.save(stored)
            if index == openIndex {
                store.saveOpenChatID(stored.id)
            }
        }
        return ChatLibrary(store: store)
    }

    private static func storedChat(_ chat: Chat, index: Int) -> StoredChat {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: -chat.daysAgo, to: .now) ?? .now
        let date = calendar.date(bySettingHour: chat.hour, minute: chat.minute, second: 0, of: day) ?? day
        // An iPad has room for an earlier question; on an iPhone it would be cut off.
        let exchanges = (isPad ? chat.earlierOnPad : []) + chat.exchanges
        let messages = exchanges.enumerated().flatMap { turn, exchange in
            [
                StoredMessage(id: "demo-\(index)-\(turn)-prompt", role: .user, text: exchange.prompt),
                StoredMessage(id: "demo-\(index)-\(turn)-response", role: .assistant, text: exchange.response)
            ]
        }
        var stored = StoredChat(id: UUID(), created: date, messages: messages)
        stored.title = chat.title
        stored.hasCustomTitle = true
        return stored
    }

    private static let chats: [Chat] = [
        Chat(title: "Lisbon weekend", daysAgo: 0, hour: 9, minute: 32, exchanges: [(
            "Plan a relaxed Saturday in Lisbon",
            """
            ### A slow day by the river

            - **9:30** Coffee and a pastel de nata in Baixa
            - **11:00** Tram 28 up to Alfama
            - **13:00** Grilled sardines near the cathedral
            - **16:00** Walk the Belém waterfront
            - **19:30** Sunset from Miradouro da Graça
            """
        ), (
            "What should I pack?",
            "Comfortable shoes for the hills, a light layer for the evening breeze, and sunscreen."
        )], earlierOnPad: [(
            "Which neighbourhood should we stay in?",
            """
            - **Alfama** for old lanes and fado at night
            - **Baixa** to walk everywhere
            - **Príncipe Real** for quiet gardens and cafés
            """
        )]),
        Chat(title: "Dinner tonight", daysAgo: 0, hour: 8, minute: 10, exchanges: [(
            "20-minute dinner with eggs, spinach and feta?",
            """
            ### Spinach and feta frittata

            1. Heat the oven to 200 °C.
            2. Wilt **two handfuls of spinach** in an oven-safe pan.
            3. Whisk **5 eggs** with salt and pepper, then pour over.
            4. Crumble **feta** on top and cook until the edges set.
            5. Bake for 8 minutes until golden.

            Serve with toast and a squeeze of lemon.
            """
        )], earlierOnPad: [(
            "What can I cook with what's in the fridge?",
            """
            - **Frittata** with any greens and cheese
            - **Fried rice** with leftover vegetables
            - **Shakshuka** if you have a tin of tomatoes
            """
        )]),
        Chat(title: "Move our meeting", daysAgo: 1, hour: 18, minute: 5, exchanges: [(
            "Write a friendly note moving our Tuesday meeting to Thursday",
            """
            **Subject:** Could we meet Thursday instead?

            Hi Sam,

            Something came up on Tuesday. Would **Thursday at 2 pm** work for you instead? I'll bring the draft so we can go through it together.

            Thanks for being flexible,
            Alex
            """
        ), (
            "Make it shorter",
            "Hi Sam, could we move Tuesday to **Thursday at 2 pm**? Thanks, Alex"
        )], earlierOnPad: [(
            "Summarise my notes: draft due Friday, Sam reviews, launch in May",
            """
            - Draft is due **Friday**
            - **Sam** reviews it
            - Launch is set for **May**
            """
        )]),
        Chat(title: "Book club picks", daysAgo: 1, hour: 12, minute: 40, exchanges: [(
            "Suggest short novels for our book club", "Try *Small Things Like These* or *Foster*, both by Claire Keegan."
        )]),
        Chat(title: "Birthday toast for Mum", daysAgo: 3, hour: 20, minute: 15, exchanges: [(
            "Help me write a birthday toast", "To Mum, who always saves us the last slice."
        )]),
        Chat(title: "Morning running plan", daysAgo: 4, hour: 7, minute: 5, exchanges: [(
            "A gentle 5K plan for beginners", "Run three mornings a week and add two minutes each time."
        )]),
        Chat(title: "Balcony herb garden", daysAgo: 6, hour: 16, minute: 30, exchanges: [(
            "Which herbs grow well on a shady balcony?", "Mint, parsley and chives cope well with shade."
        )])
    ]
}
#endif
