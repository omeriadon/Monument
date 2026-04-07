//
//  CameraViewController.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import AVFoundation
import SwiftUI
import UIKit

class CameraViewController: UIViewController {
	private let session = AVCaptureSession()

	override func viewDidLoad() {
		super.viewDidLoad()

		guard
			let device = AVCaptureDevice.default(for: .video),
			let input = try? AVCaptureDeviceInput(device: device)
		else { return }

		session.addInput(input)

		let preview = AVCaptureVideoPreviewLayer(session: session)
		preview.frame = view.bounds
		preview.videoGravity = .resizeAspectFill

		view.layer.addSublayer(preview)

		Task {
			session.startRunning()
		}
	}
}

struct CameraView: UIViewControllerRepresentable {
	func makeUIViewController(context: Context) -> UIViewController {
		CameraViewController()
	}

	func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
