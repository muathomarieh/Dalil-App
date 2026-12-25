//
//  OryxMascotView.swift
//  Dalil
//
//  Created by Muath Omarieh on 13/11/2026.
//

import SwiftUI
import RiveRuntime

/// The animated oryx from `dalil.riv`, driven through its `OryxVM` view model.
struct OryxMascotView: View {

  // MARK: - Properties
  let emotion: MascotEmotion
  let isTalking: Bool
  /// Each change plays the wave once.
  let waveCount: Int
  /// Holds still while the keyboard is up, so typing gets the main thread and the GPU to itself.
  var pausesWhileTyping = false

  // MARK: - Private Properties
  @State private var rive: Rive?
  @State private var instance: ViewModelInstance?
  @State private var isKeyboardUp = false

  private static let emotionProperty = EnumProperty(path: "emotion")
  private static let isTalkingProperty = BoolProperty(path: "isTalking")
  private static let waveProperty = TriggerProperty(path: "wave")

  // MARK: - Body
  var body: some View {
    RiveUIViewRepresentable(rive: rive)
      // Plenty for this animation, at a quarter of the work of a 120 Hz screen.
      .frameRate(.fps(30))
      .paused(pausesWhileTyping && isKeyboardUp)
      .accessibilityHidden(true)
      .task { await load() }
      .onChange(of: emotion) { _, newValue in
        instance?.setValue(of: Self.emotionProperty, to: newValue.rawValue)
      }
      .onChange(of: isTalking) { _, newValue in
        instance?.setValue(of: Self.isTalkingProperty, to: newValue)
      }
      .onChange(of: waveCount) {
        instance?.fire(trigger: Self.waveProperty)
      }
      .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
        isKeyboardUp = true
      }
      .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
        isKeyboardUp = false
      }
  }

  // MARK: - Private Methods
  private func load() async {
    guard rive == nil else { return }
    do {
      let worker = try await Worker()
      let file = try await File(source: .local("dalil", Bundle.main), worker: worker)
      let artboard = try await file.createArtboard()
      let instance = try await file.createViewModelInstance(.viewModelDefault(from: .artboardDefault(artboard)))
      let stateMachine = try await artboard.createStateMachine(binding: instance)
      instance.setValue(of: Self.emotionProperty, to: emotion.rawValue)
      instance.setValue(of: Self.isTalkingProperty, to: isTalking)
      self.instance = instance
      rive = try await Rive(file: file, artboard: artboard, stateMachine: stateMachine)
      // A greeting asked for while loading plays now.
      if waveCount > 0 { instance.fire(trigger: Self.waveProperty) }
    } catch {
      // The chat still works without the mascot.
      print("OryxMascotView: failed to load dalil.riv: \(error)")
    }
  }
}

// MARK: - Previews
#Preview {
  OryxMascotView(emotion: .happy, isTalking: true, waveCount: 0)
    .frame(height: 300)
}
