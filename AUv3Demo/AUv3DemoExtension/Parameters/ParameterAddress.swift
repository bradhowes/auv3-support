import AUv3Component
import AudioToolbox

/**
 Extensions to the C++ enum type that defines the AUParameterAddress values of the runtime parameters in the kernel.
 */
extension AUv3Demo_ParameterAddress: ParameterAddressProvider {
  public static var allCases: [Self] { [.gain] }
  public var parameterAddress: AUParameterAddress { self.rawValue }
}

extension AUParameter {
  public var parameterAddress: AUv3Demo_ParameterAddress? { .init(rawValue: self.address)? }
}
