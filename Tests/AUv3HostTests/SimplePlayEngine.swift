import AVKit
import Testing

@testable import AUv3Host

@Suite(.serialized) final class SimplePlayerEngineTests {
  let uat = SimplePlayEngine()
  let audioUnit = AVAudioUnitDelay()

  @Test func wiring() async throws {
    let rc = try? uat.setSampleLoop(.sample1)
    #expect(rc == true)
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(ok) }
    #expect(uat.isConnected)
    uat.start()
    uat.start()
    uat.stop()
    uat.stop()
    #expect(uat.startStop() == true)
    #expect(uat.startStop() == false)
  }

  @Test func noSampleLoop() async throws {
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(!ok) }
  }

  @Test func bypass() async throws {
    _ = try uat.setSampleLoop(.sample1)
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(ok) }
    uat.start()
    uat.setBypass(true)
    uat.stop()
    uat.setBypass(false)
  }

  @Test func playingRunsEngine() async throws {
    _ = try uat.setSampleLoop(.sample1)
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(ok) }
    #expect(uat.startStop() == true)
    #expect(uat.isRunning)
    #expect(uat.startStop() == false)
    #expect(!uat.isRunning)
  }

  @Test func replacingEffectDetachesPrevious() async throws {
    _ = try uat.setSampleLoop(.sample1)
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(ok) }
    #expect(audioUnit.engine === uat.engine)

    let replacement = AVAudioUnitDelay()
    uat.connectEffect(audioUnit: replacement) { ok in #expect(ok) }
    #expect(audioUnit.engine == nil)
    #expect(replacement.engine === uat.engine)
  }

  @Test func reconnectingSameEffect() async throws {
    _ = try uat.setSampleLoop(.sample1)
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(ok) }
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(ok) }
    #expect(audioUnit.engine === uat.engine)
  }

  @Test func rewiringWhilePlayingKeepsPlaying() async throws {
    _ = try uat.setSampleLoop(.sample1)
    #expect(uat.startStop() == true)
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(ok) }
    #expect(uat.isRunning)
    uat.stop()
    #expect(!uat.isRunning)
  }

  @Test func restartsAfterConfigurationChange() async throws {
    _ = try uat.setSampleLoop(.sample1)
    uat.connectEffect(audioUnit: audioUnit) { ok in #expect(ok) }
    uat.start()
    #expect(uat.isRunning)

    // The engine stops itself on a configuration change. Playback was requested, so it must start again.
    uat.engine.stop()
    NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: uat.engine)
    #expect(uat.isRunning)

    uat.stop()
    #expect(!uat.isRunning)
  }
}

@Test func missingAudioFileFromBundle() throws {
  let found = try AVAudioFile.from(name: "blah.foo", bundle: Bundle.module)
  #expect(found == nil)
}

@Test func emptyAudioFileFromBundle() throws {
  #expect(throws: Error.self) {
    let found = try AVAudioFile.from(name: "empty.wav", bundle: Bundle.module)
    #expect(found == nil)
  }
}
