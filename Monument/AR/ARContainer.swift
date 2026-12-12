//
//  ARContainer.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import SwiftUI
import UIKit

struct ARContainer: UIViewRepresentable {
	var sessionController: ARSessionController

	func makeUIView(context: Context) -> UIView {
		let view = UIView(frame: .zero)
		view.backgroundColor = .black
		return view
	}

	func updateUIView(_ uiView: UIView, context: Context) {
		sessionController.attach(to: uiView)
	}
}
