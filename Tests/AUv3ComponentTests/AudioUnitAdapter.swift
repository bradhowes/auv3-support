import AudioToolbox
import AVFoundation
import Testing
@testable import AUv3Component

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
