import AUv3Component
import AUv3Shared
import Combine
import CoreAudioKit
import os
import SwiftUI

/**
 Custom factory for creating the AUv3 SwifUI view for the audio unit kernel.
 */
@MainActor
struct ViewControllerFactory: HostingControllerFactory {

  /**
   Custom factory for creating the SwiftUI view of the audio unit. Satisfies the `HostingControllerFactory` requirement.

   - parameter audioUnit: the audio unit to install
   - returns: the view controller that is hosting the SwiftUI view of the audio unit
   */
  static func make(audioUnit: AudioUnitAdapter) -> AUv3HostingController<AUMainView> {
    guard let parameterTree = audioUnit.parameterTree,
          let gain = parameterTree.parameter(withAddress: AUv3Demo_ParameterAddress.gain.rawValue)
    else {
      fatalError("failed to get gain parameter")
    }
    // Editing a value means the factory preset no longer describes the current settings, so clear it. A user preset
    // stays current so that the user can choose 'Update' to save the changes.
    return .init(rootView: .init(gain: gain) { [weak audioUnit] in
      audioUnit?.clearCurrentPresetIfFactoryPreset()
    })
  }
}

/**
 View controller for the AUv3 view. NOTE: this class name *must* match the value found in the `Factory Function` element
 in the AUv3 Info.plist definition. If not, the AUv3 will not render.
 */
@MainActor
class AudioUnitViewController: AudioUnitViewControllerBase<ViewControllerFactory>, AUAudioUnitFactory {

  override func viewDidLoad() {
    super.viewDidLoad()
    // The audio unit can be installed before the view is loaded. Reassigning it
    // lets the base controller configure its SwiftUI view in that case.
    if let audioUnit {
      self.audioUnit = audioUnit
    }
  }

  /**
   Entry point for creating a new AUv3 component. Satisfies `AUAudioUnitFactory` protocol requirement.

   - parameter componentDescription: specification of the AUv3 component to create
   - returns: new AUAudioUnit instance
   */
  nonisolated public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
    let bundle = Bundle(for: Self.self)
    return installAudioUnit(
      try AudioUnitAdapterFactory.create(
        componentDescription: componentDescription,
        parameters: Parameters(),
        kernel: AUv3Demo_Kernel.make(std.string(bundle.auBaseName)),
        viewConfigurationManager: self
      )
    )
  }
}

extension AudioUnitViewController: AudioUnitViewConfigurationManager {}
extension AUv3Demo_Kernel: AudioRenderer {}
