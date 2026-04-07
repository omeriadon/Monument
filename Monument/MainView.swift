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
	@State private var showExtendSheet = false
	@State private var extendCount = 1
	@State private var isErasing = false

	@State private var eraseTimer: Timer?

	@Environment(\.self) private var env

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
		.safeAreaBar(edge: .bottom, alignment: .center, spacing: 10) {
			HStack(alignment: .center, spacing: 20) {
				Button {
					isDeleteMode.toggle()
					sceneManager.toolMode = isDeleteMode ? .delete : .add
					sceneManager.updateAimState()
				} label: {
					ZStack {
						if isDeleteMode {
							Image(systemName: "minus")
								.transition(.blurReplace)
						} else {
							Image(systemName: "plus")
								.transition(.blurReplace)
						}
					}
					.font(.system(size: 20, weight: .semibold))
					.foregroundStyle(isDeleteMode ? .red : .white)
					.frame(width: 50, height: 50)
					.contentShape(Circle())
					.glassEffect(.regular, in: RoundedRectangle(cornerRadius: max(0, env.deviceCornerRadius - 10)))
					.animation(.easeInOut, value: isDeleteMode)
				}
				.buttonStyle(PressScaleButtonStyle())

				Spacer()

				Button {
					sceneManager.performPrimaryAction()
				} label: {
					ZStack {
						Image(systemName: "dot.scope")
							.font(.largeTitle)
							.bold()
							.frame(width: 80, height: 80)
							.glassEffect(
								.regular.tint(isDeleteMode ? .red : .blue),
								in: .circle
							)
					}
					.animation(.easeInOut, value: isDeleteMode)
				}
				.buttonStyle(PressScaleButtonStyle())
				.disabled(!sceneManager.canPerformPrimaryAction)
				.opacity(sceneManager.canPerformPrimaryAction ? 1 : 0.4)

				Spacer()

				// Extend/Erase Button
				ZStack {
					if isDeleteMode {
						Image(systemName: "eraser.fill")
							.font(.title)
							.foregroundStyle(.red)
							.frame(width: 50, height: 50)
							.contentShape(Circle())
							.glassEffect(.regular, in: .circle)
							.scaleEffect(isErasing ? 0.9 : 1.0)
							.opacity(sceneManager.isSessionReady ? 1 : 0.4)
							.gesture(
								DragGesture(minimumDistance: 0)
									.onChanged { _ in
										guard !isErasing else { return }
										isErasing = true
										sceneManager.eraseBlockAtCrosshair()
										eraseTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
											sceneManager.eraseBlockAtCrosshair()
										}
									}
									.onEnded { _ in
										isErasing = false
										eraseTimer?.invalidate()
										eraseTimer = nil
									}
							)
							.allowsHitTesting(sceneManager.isSessionReady)
							.animation(.easeInOut, value: isErasing)
							.transition(.blurReplace)
					} else {
						Button {
							if sceneManager.selectFaceAtCrosshair() {
								extendCount = 1
								showExtendSheet = true
								sceneManager.updateExtendPreview(count: extendCount, delete: false)
							}
						} label: {
							Image(systemName: "square.resize.up")
								.font(.title)
								.foregroundStyle(.white)
								.frame(width: 50, height: 50)
								.contentShape(Circle())
								.glassEffect(.regular.tint(.blue), in: .circle)
						}
						.disabled(!sceneManager.isSessionReady || !sceneManager.canSelectFace)
						.buttonStyle(PressScaleButtonStyle())
						.opacity(sceneManager.isSessionReady ? 1 : 0.4)
						.popover(isPresented: $showExtendSheet) {
							ExtendSheetView(
								count: $extendCount,
								onConfirm: {
									sceneManager.extendFromSelectedFace(count: extendCount, delete: false)
									sceneManager.clearSelectedFace()
									showExtendSheet = false
								},
								onCancel: {
									sceneManager.clearSelectedFace()
									showExtendSheet = false
								}
							)
							.presentationDetents([.height(130)])
							.presentationBackgroundInteraction(.enabled)
							.interactiveDismissDisabled()
							.presentationCompactAdaptation(.popover)
						}
						.transition(.blurReplace)
					}
				}
				.animation(.easeInOut, value: isDeleteMode)
			}
			.padding(15)
			.padding(.horizontal)
			.glassEffect(
				.clear,
				in: RoundedRectangle(cornerRadius: max(0, env.deviceCornerRadius - 10))
			)
			.padding(10)
		}
		.ignoresSafeArea()
		.onChange(of: extendCount) { _, newCount in
			sceneManager.updateExtendPreview(count: newCount, delete: false)
		}
		.onAppear {
			guard !showARView else { return }
			sceneManager.toolMode = isDeleteMode ? .delete : .add
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
				showARView = true
			}
		}
	}
}

private struct ExtendSheetView: View {
	@Binding var count: Int
	let onConfirm: () -> Void
	let onCancel: () -> Void

	var body: some View {
		VStack {
			HStack {
				Button {
					onCancel()
				} label: {
					Image(systemName: "xmark")
				}
				.foregroundStyle(.red)
				.padding(10)
				.glassEffect(.clear, in: .circle)

				Spacer()

				Button {
					onConfirm()
				} label: {
					Image(systemName: "checkmark")
				}
				.foregroundStyle(.green)
				.padding(10)
				.glassEffect(.clear, in: .circle)
			}
			GlassEffectContainer(spacing: 10) {
				HStack {
					Button {
						count = max(1, count - 10)
					} label: {
						Label("Decrement 10", systemImage: "backward")
							.frame(width: 27, height: 27)
					}
					.buttonStyle(.glass)
					.buttonBorderShape(.circle)

					Button {
						count = max(1, count - 1)
					} label: {
						Label("Decrement 1", systemImage: "minus")
							.frame(width: 27, height: 27)
					}
					.buttonStyle(.glass)
					.buttonBorderShape(.circle)

					Text(String(format: "%02d", count))
						.font(.title)
						.contentTransition(.numericText())
						.padding(10)
						.glassEffect(.clear, in: .circle)
						.frame(minWidth: 44)
						.padding(.horizontal, 20)
						.animation(.snappy, value: count)

					Button {
						count = min(99, count + 1)
					} label: {
						Label("Increment 1", systemImage: "plus")
							.frame(width: 27, height: 27)
					}
					.buttonStyle(.glass)
					.buttonBorderShape(.circle)

					Button {
						count = min(99, count + 10)
					} label: {
						Label("Increment 10", systemImage: "forward")
							.frame(width: 27, height: 27)
					}
					.buttonStyle(.glass)
					.buttonBorderShape(.circle)
				}
				.foregroundStyle(.white)
			}
		}
		.monospaced()
		.labelStyle(.iconOnly)
		.font(.title2)
		.padding()
		.imageScale(.large)
	}
}

private struct PressScaleButtonStyle: ButtonStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.scaleEffect(configuration.isPressed ? 0.9 : 1.0)
	}
}

extension EnvironmentValues {
	var deviceCornerRadius: CGFloat {
		let envText = String(describing: self)
		let pattern = /EnvironmentPropertyKey<DisplayCornerRadiusKey> = Optional\(([\d.]+)\)/
		guard let match = envText.firstMatch(of: pattern),
		      let value = Float(match.1) else { return 0 }
		return CGFloat(value)
	}
}
