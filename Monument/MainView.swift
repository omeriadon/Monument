//
//  MainView.swift
//  Monument
//
//  Created by Codex on 8/4/2026.
//

import SwiftUI

struct MainView: View {
	private let onExit: () -> Void

	@Environment(\.scenePhase) private var scenePhase

	@State private var worldState: WorldState
	@State private var sessionController: ARSessionController
	@State private var showSettings = false
	@State private var showColourMenu = false
	@State private var showExtendSheet = false
	@State private var showExitConfirmation = false
	@State private var extendCount = 1
	@State private var isErasing = false
	@State private var saveBannerText: String?
	@State private var eraseTimer: Timer?

	init(onExit: @escaping () -> Void = {}) {
		let worldState = WorldState()
		_worldState = State(initialValue: worldState)
		_sessionController = State(initialValue: ARSessionController(worldState: worldState))
		self.onExit = onExit
	}

	var body: some View {
		ZStack(alignment: .center) {
			ARContainer(sessionController: sessionController)
				.ignoresSafeArea()
				.allowsHitTesting(false)

			Image(systemName: "scope")
				.resizable()
				.foregroundStyle(.white)
				.frame(width: 20, height: 20)

			ZStack {
				if !sessionController.allowsInteraction {
					loadingIndicator
						.glassEffectTransition(.materialize)
				}
			}
			.animation(.easeInOut, value: sessionController.allowsInteraction)

			if let saveBannerText {
				VStack {
					Text(saveBannerText)
						.padding(12)
						.glassEffect(.regular, in: .capsule)
					Spacer()
				}
				.padding(.top, 92)
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.ignoresSafeArea()
		.statusBarHidden()
		.overlay(alignment: .topTrailing) {
			topChrome
				.padding(.top, 13) // aligns vertically with Dynamic Island
				.padding(.trailing, 8)
		}
		.overlay(alignment: .bottomTrailing) {
			colorMenu
				.padding(.trailing, 20)
				.padding(.bottom, 20)
		}
		.safeAreaInset(edge: .top, spacing: 15) {
			if showSettings {
				settingsPanel
					.glassEffectTransition(.materialize)
					.padding(.horizontal, 16)
					.transition(.move(edge: .top).combined(with: .opacity))
			}
		}
		.safeAreaInset(edge: .bottom, spacing: 0) {
			bottomBar
		}
		.task {
			await sessionController.activate()
		}
		.onChange(of: scenePhase) { _, newPhase in
			sessionController.handleScenePhase(newPhase)
		}
		.onDisappear {
			stopEraseTimer()
			sessionController.shutdown()
		}
		.animation(.easeInOut(duration: 0.22), value: showSettings)
		.animation(.easeInOut(duration: 0.18), value: showColourMenu)
	}

	private var topChrome: some View {
		GlassEffectContainer(spacing: 14) {
			HStack(spacing: 12) {
				if showSettings {
					Button {
						stopEraseTimer()
						if worldState.hasUnsavedChanges {
							showExitConfirmation = true
						} else {
							dismissGame()
						}
					} label: {
						Image(systemName: "chevron.left")
							.font(.title3.bold())
							.frame(width: 50, height: 50)
					}
					.buttonStyle(PressScaleButtonStyle())
					.confirmationDialog(
						"Discard your unsaved build?",
						isPresented: $showExitConfirmation,
						titleVisibility: .visible
					) {
						Button("Discard Changes", role: .destructive) { dismissGame() }
						Button("Cancel", role: .cancel) {}
					} message: {
						Text("You have blocks that are not saved to UserDefaults yet.")
					}
					.transition(.scale(scale: 0.4, anchor: .trailing).combined(with: .opacity))

					#if DEBUG
					lidarBadge
						.transition(.scale(scale: 0.4, anchor: .trailing).combined(with: .opacity))
					#endif
				}

				Button {
					withAnimation(.snappy(duration: 0.32, extraBounce: 0.05)) {
						showSettings.toggle()
					}
				} label: {
					Image(systemName: "slider.horizontal.3")
						.font(.title3)
						.padding(5)
				}
				.buttonStyle(PressScaleButtonStyle())
			}
			.padding(5)
			.glassEffect(
				.clear,
				in: RoundedRectangle(cornerRadius: 20)
			)
			.padding(.trailing)
		}
	}

	#if DEBUG
	private var lidarBadge: some View {
		HStack(spacing: 8) {
			Circle()
				.fill(sessionController.isLiDARActive ? Color.green : Color.orange)
				.frame(width: 8, height: 8)
			Text(sessionController.isLiDARActive ? "LiDAR" : "No LiDAR")
				.font(.caption.weight(.semibold))
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 10)
		.glassEffect(.regular, in: Capsule())
	}
	#endif // DEBUG

	private var settingsPanel: some View {
		VStack(alignment: .leading, spacing: 14) {
			HStack {
				Text("Settings")
					.font(.headline)
				Spacer()
				if worldState.hasUnsavedChanges {
					Label("Unsaved", systemImage: "circle.fill")
						.font(.headline)
						.foregroundStyle(.yellow)
						.transition(.blurReplace)
				}
			}
			.animation(.easeInOut, value: worldState.hasUnsavedChanges)

			HStack(spacing: 12) {
				Button {
					handleSave()
				} label: {
					Label("Save Build", systemImage: "square.and.arrow.down")
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)
				.buttonBorderShape(.roundedRectangle(radius: 14))
			}
		}
		.padding()
		.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 30))
	}

	private var bottomBar: some View {
		HStack(alignment: .center, spacing: 20) {
			Button {
				showColourMenu = false
				stopEraseTimer()
				worldState.setToolMode(worldState.toolMode == .add ? .delete : .add)
			} label: {
				Image(systemName: worldState.toolMode.symbol)
					.font(.system(size: 20, weight: .semibold))
					.foregroundStyle(worldState.toolMode == .delete ? .red : .white)
					.frame(width: 50, height: 50)
					.glassEffect(.regular, in: .circle)
			}
			.buttonStyle(PressScaleButtonStyle())

			Spacer()

			Button {
				worldState.performPrimaryAction()
			} label: {
				Image(systemName: "dot.scope")
					.font(.largeTitle.bold())
					.frame(width: 80, height: 80)
					.glassEffect(
						.regular.tint(worldState.toolMode == .delete ? .red : .blue),
						in: .circle
					)
			}
			.buttonStyle(PressScaleButtonStyle())
			.disabled(!sessionController.allowsInteraction || !worldState.canPerformPrimaryAction)
			.opacity(sessionController.allowsInteraction && worldState.canPerformPrimaryAction ? 1 : 0.4)

			Spacer()

			if worldState.toolMode == .delete {
				Image(systemName: "eraser.fill")
					.font(.title2)
					.foregroundStyle(.red)
					.frame(width: 50, height: 50)
					.glassEffect(.regular, in: .circle)
					.scaleEffect(isErasing ? 0.92 : 1)
					.opacity(sessionController.allowsInteraction ? 1 : 0.4)
					.gesture(
						DragGesture(minimumDistance: 0)
							.onChanged { _ in
								guard eraseTimer == nil, sessionController.allowsInteraction else { return }
								isErasing = true
								worldState.eraseBlockAtCrosshair()
								eraseTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
									Task { @MainActor in
										worldState.eraseBlockAtCrosshair()
									}
								}
							}
							.onEnded { _ in
								stopEraseTimer()
							}
					)
			} else {
				Button {
					guard sessionController.allowsInteraction else { return }
					if worldState.selectFaceAtCrosshair() {
						extendCount = 1
						showExtendSheet = true
						worldState.updateExtendPreview(count: extendCount, delete: false)
					}
				} label: {
					Image(systemName: "square.resize.up")
						.font(.title2)
						.foregroundStyle(.white)
						.frame(width: 50, height: 50)
						.glassEffect(.regular.tint(.blue), in: .circle)
				}
				.buttonStyle(PressScaleButtonStyle())
				.disabled(!sessionController.allowsInteraction || !worldState.canSelectFace)
				.opacity(sessionController.allowsInteraction && worldState.canSelectFace ? 1 : 0.4)
				.popover(
					isPresented: $showExtendSheet,
					attachmentAnchor: .point(.topTrailing),
					arrowEdge: .bottom
				) {
					ExtendSheetView(
						count: $extendCount,
						onConfirm: {
							worldState.extendFromSelectedFace(count: extendCount, delete: false)
							worldState.clearSelectedFace()
							showExtendSheet = false
						},
						onCancel: {
							worldState.clearSelectedFace()
							showExtendSheet = false
						}
					)
					.presentationDetents([.height(130)])
					.presentationBackgroundInteraction(.enabled)
					.interactiveDismissDisabled()
					.presentationCompactAdaptation(.popover)
				}
			}
		}
		.padding(15)
		.padding(.horizontal)
		.glassEffect(
			.clear,
			in: ConcentricRectangle(
				corners: .concentric(minimum: 3),
				isUniform: true
			)
		)
		.padding(.horizontal, 10)
		.onChange(of: extendCount) { _, newCount in
			worldState.updateExtendPreview(count: newCount, delete: false)
		}
		.onChange(of: worldState.toolMode) { _, newMode in
			if newMode == .delete {
				showColourMenu = false
				worldState.clearSelectedFace()
			} else {
				stopEraseTimer()
			}
		}
	}

	private var colorMenu: some View {
		GlassEffectContainer(spacing: 12) {
			VStack(alignment: .trailing, spacing: 10) {
				if showColourMenu {
					VStack(alignment: .trailing, spacing: 12) {
						LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 10), count: 4), spacing: 10) {
							ForEach(BlockColor.allCases) { color in
								Button {
									worldState.setPlacementColor(color)
									withAnimation(.easeInOut(duration: 0.18)) {
										showColourMenu = false
									}
								} label: {
									RoundedRectangle(cornerRadius: 14)
										.fill(color.swiftUIColor)
										.frame(width: 44, height: 44)
										.overlay {
											if worldState.selectedColor == color {
												Image(systemName: "checkmark")
													.bold()
													.font(.title2)
													.foregroundStyle(.white)
											}
										}
								}
								.buttonStyle(.plain)
							}
						}
						Button {
							metallicBinding.wrappedValue.toggle()
						} label: {
							HStack {
								Image(systemName: metallicBinding.wrappedValue ? "sparkles" : "cube")
									.contentTransition(.symbolEffect(.replace.upUp.byLayer, options: .nonRepeating))

								Text(metallicBinding.wrappedValue ? "Metallic" : "Plastic")
									.contentTransition(.numericText())

								Spacer()
							}
							.padding(.leading)
							.frame(height: 44)
							.glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 14))
							.contentShape(RoundedRectangle(cornerRadius: 14))
						}
						.buttonStyle(.plain)
					}
					.padding()
					.fixedSize()
					.glassEffect(.clear.interactive(), in: RoundedRectangle(cornerRadius: 30))
				}

				Button {
					withAnimation(.easeInOut(duration: 0.2)) {
						showColourMenu.toggle()
					}
					stopEraseTimer()
				} label: {
					Circle()
						.fill(worldState.selectedColor.swiftUIColor)
						.frame(width: 55, height: 55)
						.overlay {
							ZStack {
								if worldState.selectedFinish == .metallic {
									Image(systemName: "sparkles")
										.foregroundStyle(.white)
										.transition(.blurReplace)
								}
							}
							.animation(
								.easeInOut,
								value: worldState.selectedFinish
							)
						}
						.padding(10)
						.glassEffect(.clear.interactive(), in: Circle())
				}
				.buttonStyle(.plain)
				.disabled(worldState.toolMode == .delete)
				.opacity(worldState.toolMode == .delete ? 0.4 : 1)
			}
		}
	}

	private var loadingIndicator: some View {
		VStack(spacing: 10) {
			ProgressView()
				.font(.title)
				.progressViewStyle(.circular)
				.tint(.white)
			if sessionController.phase == .failed {
				Text(sessionController.failureMessage ?? "AR unavailable")
					.foregroundStyle(.white.opacity(0.9))
					.font(.footnote)
			} else {
				Text("Localising...")
			}
		}
		.padding(10)
		.glassEffect(
			.regular,
			in: RoundedRectangle(cornerRadius: 15)
		)
	}

	private var metallicBinding: Binding<Bool> {
		Binding(
			get: { worldState.selectedFinish == .metallic },
			set: { worldState.setPlacementFinish($0 ? .metallic : .matte) }
		)
	}

	private func handleSave() {
		let success = worldState.saveSnapshot()
		withAnimation(.easeInOut(duration: 0.18)) {
			saveBannerText = success ? "Build saved to UserDefaults." : "Save failed."
		}

		Task { @MainActor in
			try? await Task.sleep(for: .seconds(2))
			withAnimation(.easeInOut(duration: 0.18)) {
				saveBannerText = nil
			}
		}
	}

	private func dismissGame() {
		stopEraseTimer()
		sessionController.shutdown()
		onExit()
	}

	private func stopEraseTimer() {
		isErasing = false
		eraseTimer?.invalidate()
		eraseTimer = nil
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
						.padding(.horizontal, 10)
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
			.scaleEffect(configuration.isPressed ? 0.9 : 1)
	}
}

enum BlockColor: String, CaseIterable, Identifiable, Codable {
	case white, lightGray, gray, darkGray, black
	case red, orange, yellow, green, blue, purple, pink

	var id: String {
		rawValue
	}

	var name: String {
		switch self {
		case .white: "White"
		case .lightGray: "Light Gray"
		case .gray: "Gray"
		case .darkGray: "Dark Gray"
		case .black: "Black"
		case .red: "Red"
		case .orange: "Orange"
		case .yellow: "Yellow"
		case .green: "Green"
		case .blue: "Blue"
		case .purple: "Purple"
		case .pink: "Pink"
		}
	}

	var uiColor: UIColor {
		switch self {
		case .white: UIColor(red: 0.95, green: 0.95, blue: 0.93, alpha: 1)
		case .lightGray: UIColor(red: 0.73, green: 0.74, blue: 0.76, alpha: 1)
		case .gray: UIColor(red: 0.53, green: 0.55, blue: 0.58, alpha: 1)
		case .darkGray: UIColor(red: 0.27, green: 0.29, blue: 0.33, alpha: 1)
		case .black: UIColor(red: 0.09, green: 0.1, blue: 0.12, alpha: 1)
		case .red: UIColor(red: 0.86, green: 0.28, blue: 0.23, alpha: 1)
		case .orange: UIColor(red: 0.94, green: 0.59, blue: 0.19, alpha: 1)
		case .yellow: UIColor(red: 0.92, green: 0.81, blue: 0.2, alpha: 1)
		case .green: UIColor(red: 0.26, green: 0.69, blue: 0.36, alpha: 1)
		case .blue: UIColor(red: 0.25, green: 0.46, blue: 0.86, alpha: 1)
		case .purple: UIColor(red: 0.55, green: 0.35, blue: 0.82, alpha: 1)
		case .pink: UIColor(red: 0.89, green: 0.38, blue: 0.61, alpha: 1)
		}
	}

	var selectionUIColor: UIColor {
		let white: CGFloat = 0.16
		return uiColor.withMixing(white: white)
	}

	var swiftUIColor: Color {
		Color(uiColor)
	}
}

private extension UIColor {
	func withMixing(white amount: CGFloat) -> UIColor {
		var red: CGFloat = 0
		var green: CGFloat = 0
		var blue: CGFloat = 0
		var alpha: CGFloat = 0
		guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return self }
		return UIColor(
			red: min(1, red + amount),
			green: min(1, green + amount),
			blue: min(1, blue + amount),
			alpha: alpha
		)
	}
}
