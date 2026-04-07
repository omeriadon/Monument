//
//  RealityView.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import ARKit
import RealityKit
import SwiftUI

struct MainView: View {
	@State private var sceneManager = SceneManager()
	@State private var showARView = false
	@State private var toolMode: BlockToolMode = .add

	var body: some View {
		ZStack(alignment: .center) {
			if showARView {
				ARContainer(sceneManager: sceneManager)
					.ignoresSafeArea()
			} else {
				Color.black.ignoresSafeArea()
			}

			if !sceneManager.isSessionReady {
				VStack(spacing: 14) {
					ProgressView()
						.progressViewStyle(.circular)
						.tint(.white)
					Text(sceneManager.loadingMessage)
						.foregroundStyle(.white.opacity(0.9))
						.font(.footnote)
				}
				.padding(.horizontal, 18)
				.padding(.vertical, 14)
				.background(.black.opacity(0.5))
				.clipShape(RoundedRectangle(cornerRadius: 12))
			}

			Circle()
				.strokeBorder(.white.opacity(0.85), lineWidth: 1)
				.frame(width: 20, height: 20)

			VStack {
				Spacer()
				HStack(spacing: 0) {
					HStack {
						Picker("Mode", selection: $toolMode) {
							ForEach(BlockToolMode.allCases) { mode in
								Text(mode.rawValue).tag(mode)
							}
						}
						.pickerStyle(.segmented)
						.frame(width: 130)
						.tint(.white.opacity(0.9))
						.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 8))

						Spacer(minLength: 0)
					}
					.frame(maxWidth: .infinity)

					HStack {
						Spacer(minLength: 0)
						Button {
							sceneManager.performPrimaryAction()
						} label: {
							cameraButtonFill(color: toolMode == .delete ? .red : .white)
						}
						.buttonStyle(PressScaleButtonStyle())
						.disabled(!sceneManager.canPerformPrimaryAction)
						.opacity(sceneManager.canPerformPrimaryAction ? 1 : 0.4)
						Spacer(minLength: 0)
					}
					.frame(maxWidth: .infinity)

					HStack {
						Spacer(minLength: 0)
					}
					.frame(maxWidth: .infinity)
				}
				.padding(.horizontal, 14)
				.padding(.bottom, 48)
			}
		}
		.onAppear {
			guard !showARView else { return }
			sceneManager.toolMode = toolMode
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
				showARView = true
			}
		}
		.onChange(of: toolMode) { _, newMode in
			sceneManager.toolMode = newMode
			sceneManager.updateAimState()
		}
	}

	@ViewBuilder
	private func cameraButtonFill(color: Color) -> some View {
		ZStack {
			Circle()
				.frame(width: 72, height: 72)
				.glassEffect(.clear, in: Circle())
			Circle()
				.fill(color)
				.frame(width: 58, height: 58)
		}
	}
}

private struct PressScaleButtonStyle: ButtonStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.scaleEffect(configuration.isPressed ? 0.9 : 1.0)
			.animation(.easeOut(duration: 0.12), value: configuration.isPressed)
	}
}
