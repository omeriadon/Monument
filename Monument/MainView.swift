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
	@State private var isDeleteMode = false
	@State private var isLinePressing = false

	var body: some View {
		ScrollView {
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
					.background(.ultraThinMaterial)
					.clipShape(RoundedRectangle(cornerRadius: 12))
				}

				Image(systemName: "scope")
					.resizable()
					.foregroundStyle(.white)
					.frame(width: 20, height: 20)
			}
			.containerRelativeFrame([.horizontal, .vertical])
		}
		.scrollDisabled(true)
		.ignoresSafeArea()
		.safeAreaInset(edge: .bottom, alignment: .center, spacing: 10) {
			HStack(alignment: .center, spacing: 20) {
				Button {
					isDeleteMode.toggle()
					sceneManager.toolMode = isDeleteMode ? .delete : .add
					sceneManager.updateAimState()
				} label: {
					Image(systemName: isDeleteMode ? "minus" : "plus")
						.font(.system(size: 20, weight: .semibold))
						.foregroundStyle(isDeleteMode ? .red : .white)
						.frame(width: 50, height: 50)
						.glassEffect(.regular, in: .circle)
				}
				.buttonStyle(PressScaleButtonStyle())
				
				Spacer()
				
				Button {
					sceneManager.performPrimaryAction()
				} label: {
					shutterButton(color: isDeleteMode ? .red : .white, size: 80)
				}
				.buttonStyle(PressScaleButtonStyle())
				.disabled(!sceneManager.canPerformPrimaryAction)
				.opacity(sceneManager.canPerformPrimaryAction ? 1 : 0.4)
				
				Spacer()

				lineDrawButton(size: 50)
			}
			.padding(.horizontal, 28)
			.padding(.vertical, 16)
			.glassEffect(
				.clear,
				in: ConcentricRectangle(corners: .concentric(), isUniform: true)
			)
		}
		.onAppear {
			guard !showARView else { return }
			sceneManager.toolMode = isDeleteMode ? .delete : .add
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
				showARView = true
			}
		}
	}

	@ViewBuilder
	private func shutterButton(color: Color, size: CGFloat) -> some View {
		ZStack {
			Circle()
				.frame(width: size, height: size)
				.glassEffect(.regular, in: .circle)
			Circle()
				.fill(color)
				.frame(width: size * 0.8, height: size * 0.8)
		}
	}
	
	@ViewBuilder
	private func lineDrawButton(size: CGFloat) -> some View {
		Image(systemName: "line.diagonal")
			.font(.system(size: 18, weight: .semibold))
			.foregroundStyle(isDeleteMode ? .red : .white)
			.frame(width: size, height: size)
			.glassEffect(.regular, in: .circle)
			.scaleEffect(isLinePressing ? 0.9 : 1.0)
			.opacity(sceneManager.isSessionReady ? 1 : 0.4)
			.gesture(
				DragGesture(minimumDistance: 0)
					.onChanged { _ in
						if !isLinePressing {
							isLinePressing = true
							sceneManager.startLineStroke()
						}
						sceneManager.continueLineStroke()
					}
					.onEnded { _ in
						isLinePressing = false
						sceneManager.endLineStroke()
					}
			)
			.disabled(!sceneManager.isSessionReady)
	}
}

private struct PressScaleButtonStyle: ButtonStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.scaleEffect(configuration.isPressed ? 0.9 : 1.0)
			.animation(.easeOut(duration: 0.12), value: configuration.isPressed)
	}
}
