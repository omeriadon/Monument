//
//  ContentView.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import SwiftUI

struct ContentView: View {
	@State private var isPresentingGame = false

	var body: some View {
		NavigationStack {
			ZStack {
				LinearGradient(
					colors: [
						Color.black,
						Color(red: 0.08, green: 0.08, blue: 0.1),
					],
					startPoint: .top,
					endPoint: .bottom
				)
				.ignoresSafeArea()

				Button {
					isPresentingGame = true
				} label: {
					Label("Play Game", systemImage: "play")
						.padding(.horizontal, 16)
						.padding(.vertical, 10)
						.background(Color.white.opacity(0.14))
						.clipShape(Capsule())
				}
				.buttonStyle(.plain)
			}
			.toolbar {
				ToolbarItem(placement: .title) {
					Text("Monument")
						.fontDesign(.monospaced)
						.font(.largeTitle)
				}
			}
		}
		.fullScreenCover(isPresented: $isPresentingGame) {
			MainView {
				isPresentingGame = false
			}
			.interactiveDismissDisabled()
		}
	}
}

#Preview {
	ContentView()
}
