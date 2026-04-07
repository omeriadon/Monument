//
//  ContentView.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import SwiftUI

struct ContentView: View {
	var body: some View {
		NavigationStack {
			ZStack {
				LinearGradient(
					colors: [
						Color.black,
						Color(red: 0.08, green: 0.08, blue: 0.1)
					],
					startPoint: .top,
					endPoint: .bottom
				)
				.ignoresSafeArea()

				NavigationLink {
					MainView()
				} label: {
					Label("Play Game", systemImage: "play")
						.padding(10)
						.glassEffect(.regular)
				}
			}
			.toolbar {
				ToolbarItem(placement: .title) {
					Text("Monument")
						.fontDesign(.monospaced)
						.font(.largeTitle)
				}
			}
		}
	}
}

#Preview {
	ContentView()
}
