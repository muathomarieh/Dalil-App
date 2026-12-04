//
//  CameraPicker.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import SwiftUI
import UIKit

/// The system camera (`UIImagePickerController`). Check `isAvailable` first: the simulator has no camera.
struct CameraPicker: UIViewControllerRepresentable {

  // MARK: - Properties
  static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

  /// Shows the system's square crop after the shot (profile photos).
  var allowsEditing = false
  let onCapture: (UIImage) -> Void
  @Environment(\.dismiss) private var dismiss

  // MARK: - UIViewControllerRepresentable
  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.allowsEditing = allowsEditing
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

  func makeCoordinator() -> Coordinator {
    Coordinator(parent: self)
  }

  // MARK: - Coordinator
  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let parent: CameraPicker

    init(parent: CameraPicker) {
      self.parent = parent
    }

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
      if let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage {
        parent.onCapture(image)
      }
      parent.dismiss()
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      parent.dismiss()
    }
  }
}
