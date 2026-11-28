import AudioToolbox
import AVFoundation
import DSPHeaders
import Testing
@testable import AUv3Component

private struct MockParameterSource: ParameterSource {
  let parameterTree = AUParameterTree.createTree(withChildren: [])
  let factoryPresets: [AUAudioUnitPreset] = []
  let parameters: [AUParameter] = []
  func useFactoryPreset(_ preset: AUAudioUnitPreset) {}
}

private struct MockKernel: AudioRenderer {
  func getParameterValueObserverBlock() -> AUImplementorValueObserver { { _, _ in } }
  func getParameterValueProviderBlock() -> AUImplementorValueProvider { { _ in 0.0 } }
  func setRenderingFormat(_ busCount: Int, _ format: AVAudioFormat, _ maxFramesToRender: AUAudioFrameCount) {}
  func deallocateRenderResources() {}
  func bridge() -> DSPHeaders.TypeErasedKernel { .init() }
  func getBypass() -> Bool { false }
  func setBypass(_ bypass: Bool) {}
}

@Suite struct AudioUnitAdapterSampleRateTests {

  private func makeAudioUnit() throws -> AudioUnitAdapter {
    let acd = AudioComponentDescription(
      componentType: kAudioUnitType_Effect,
      componentSubType: 0x74657374, // 'test'
      componentManufacturer: 0x42524148, // 'BRAH'
      componentFlags: 0,
      componentFlagsMask: 0
    )
    let audioUnit = try AudioUnitAdapter(componentDescription: acd, options: [])
    audioUnit.configure(parameters: MockParameterSource(), kernel: MockKernel())
    return audioUnit
  }

  @Test func allocatesWithMatchingSampleRates() throws {
    let audioUnit = try makeAudioUnit()
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000.0, channels: 2))
    try audioUnit.inputBusses[0].setFormat(format)
    try audioUnit.outputBusses[0].setFormat(format)
    try audioUnit.allocateRenderResources()
    #expect(audioUnit.renderResourcesAllocated)
    audioUnit.deallocateRenderResources()
  }

  @Test func rejectsMismatchedSampleRates() throws {
    let audioUnit = try makeAudioUnit()
    let input = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000.0, channels: 2))
    let output = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100.0, channels: 2))
    try audioUnit.inputBusses[0].setFormat(input)
    try audioUnit.outputBusses[0].setFormat(output)
    let error = #expect(throws: NSError.self) { try audioUnit.allocateRenderResources() }
    #expect(error?.code == Int(kAudioUnitErr_FormatNotSupported))
    #expect(!audioUnit.renderResourcesAllocated)
  }
}

@Suite struct AudioUnitAdapterFormatTests {

  private func makeAudioUnit() throws -> AudioUnitAdapter {
    let acd = AudioComponentDescription(
      componentType: kAudioUnitType_Effect,
      componentSubType: 0x74657374, // 'test'
      componentManufacturer: 0x42524148, // 'BRAH'
      componentFlags: 0,
      componentFlagsMask: 0
    )
    return try AudioUnitAdapter(componentDescription: acd, options: [])
  }

  @Test func acceptsDeinterleavedFloat32() throws {
    let audioUnit = try makeAudioUnit()
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000.0, channels: 1))
    try audioUnit.inputBusses[0].setFormat(format)
    try audioUnit.outputBusses[0].setFormat(format)
    #expect(audioUnit.inputBusses[0].format == format)
    #expect(audioUnit.outputBusses[0].format == format)
  }

  @Test func rejectsInterleavedFloat32() throws {
    let audioUnit = try makeAudioUnit()
    let format = try #require(
      AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100.0, channels: 2, interleaved: true)
    )
    #expect(throws: (any Error).self) { try audioUnit.inputBusses[0].setFormat(format) }
    #expect(throws: (any Error).self) { try audioUnit.outputBusses[0].setFormat(format) }
    #expect(audioUnit.inputBusses[0].format.isInterleaved == false)
    #expect(audioUnit.outputBusses[0].format.isInterleaved == false)
  }

  @Test func rejectsInt16() throws {
    let audioUnit = try makeAudioUnit()
    let format = try #require(
      AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 44_100.0, channels: 2, interleaved: false)
    )
    #expect(throws: (any Error).self) { try audioUnit.inputBusses[0].setFormat(format) }
    #expect(throws: (any Error).self) { try audioUnit.outputBusses[0].setFormat(format) }
    #expect(audioUnit.outputBusses[0].format.commonFormat == .pcmFormatFloat32)
  }

  @Test func supportedFormatCheck() throws {
    let float32 = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100.0, channels: 2))
    let interleaved = try #require(
      AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100.0, channels: 2, interleaved: true)
    )
    let float64 = try #require(
      AVAudioFormat(commonFormat: .pcmFormatFloat64, sampleRate: 44_100.0, channels: 2, interleaved: false)
    )
    #expect(AudioUnitAdapter.isSupported(format: float32))
    #expect(!AudioUnitAdapter.isSupported(format: interleaved))
    #expect(!AudioUnitAdapter.isSupported(format: float64))
  }
}
