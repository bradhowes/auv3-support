import AVKit
import ComposableArchitecture
import Testing
import Observation
import Synchronization

@testable import AUv3Host

@MainActor
struct EngineFeatureTests {

  @Test func loaderStateNotifiesObservers() {
    let description = AudioComponentDescription(componentType: .init("aufx"), componentSubType: .init("dEm2"), componentManufacturer: .init("BRay"), componentFlags: 0, componentFlagsMask: 0)
    let config = HostConfig(name: "Demo", version: "1", appStoreId: "", componentDescription: description, sampleLoop: .sample1, appStoreVisitor: { _ in })
    let store = Store(initialState: HostFeature.State(config: config)) { HostFeature() }
    let loader = store.scope(state: \.loader, action: \.loader)
    let changed = Mutex(false)
    withObservationTracking {
      _ = loader.status
    } onChange: {
      changed.withLock { $0 = true }
    }
    store.send(.loader(.maxWaitReached))
    #expect(changed.withLock { $0 })
    #expect(loader.status == AudioUnitLoaderError.componentNotFound.description)
  }

  @Test func loadedComponentUpdatesHostAndEngine() async {
    let description = AudioComponentDescription(componentType: .init("aufx"), componentSubType: .init("dEm2"), componentManufacturer: .init("BRay"), componentFlags: 0, componentFlagsMask: 0)
    let config = HostConfig(name: "Demo", version: "1", appStoreId: "", componentDescription: description, sampleLoop: .sample1, appStoreVisitor: { _ in })
    let (playbackChanges, continuation) = AsyncStream<Bool>.makeStream()
    continuation.finish()
    let store = Store(initialState: HostFeature.State(config: config)) { HostFeature() } withDependencies: {
      $0.simplePlayEngine.stop = {}
      $0.simplePlayEngine.setSampleLoop = { _ in true }
      $0.simplePlayEngine.connectEffect = { _ in }
      $0.simplePlayEngine.playbackStateChanges = { playbackChanges }
    }
    let changed = Mutex(false)
    withObservationTracking { _ = store.auViewController } onChange: { changed.withLock { $0 = true } }
    let task = store.send(.loader(.audioUnitCreated(.init(audioUnit: AVAudioUnitDelay(), viewController: .init()))))
    for _ in 0..<100 where !store.engine.isEnabled {
      await Task.yield()
    }
    task.cancel()
    #expect(changed.withLock { $0 })
    #expect(store.auViewController != nil)
    #expect(store.loader.status.isEmpty)
    #expect(store.engine.isEnabled)
  }

  @Test func startStopBypass() async {
    var engineRunning = false
    var effectBypassed = false

    let store = TestStore(initialState: EngineFeature.State.init()) {
      EngineFeature()
    } withDependencies: {
      $0.simplePlayEngine.startStop = { engineRunning.toggle(); return engineRunning }
      $0.simplePlayEngine.setBypass = { value in effectBypassed = value }
    }

    await store.send(.bypassButtonTapped)
    #expect(effectBypassed == false)

    await store.send(.playButtonTapped) {
      $0.isPlaying = true
      #expect($0.playButtonImageName == "stop.fill")
      #expect($0.bypassButtonImageName == "waveform")
    }

    await store.send(.bypassButtonTapped) {
      $0.isBypassed = true
      #expect($0.bypassButtonImageName == "minus")
    }

    #expect(effectBypassed == true)

    await store.send(.playButtonTapped) {
      $0.isBypassed = false
      $0.isPlaying = false
      #expect($0.playButtonImageName == "play.fill")
    }
  }

  @Test func connectEffectOk() async throws {
    var stopCalled = false
    let store = TestStore(initialState: EngineFeature.State.init()) {
      EngineFeature()
    } withDependencies: {
      $0.simplePlayEngine.stop = { stopCalled = true }
      $0.simplePlayEngine.setSampleLoop = { _ in true }
      $0.simplePlayEngine.connectEffect = { _ in }
      $0.simplePlayEngine.playbackStateChanges = { AsyncStream { $0.finish() } }
    }

    let audioUnit = AVAudioUnitDelay()
    let sampleLoop: SampleLoop = .sample1

    await store.send(.connectEffect(audioUnit, sampleLoop)) {
      $0.isEnabled = true
    }

    #expect(stopCalled)
  }

  @Test func engineStoppingPlaybackUpdatesState() async throws {
    let (playbackStateChanges, continuation) = AsyncStream.makeStream(of: Bool.self)
    let store = TestStore(initialState: EngineFeature.State.init()) {
      EngineFeature()
    } withDependencies: {
      $0.simplePlayEngine.stop = {}
      $0.simplePlayEngine.setSampleLoop = { _ in true }
      $0.simplePlayEngine.connectEffect = { _ in }
      $0.simplePlayEngine.startStop = { true }
      $0.simplePlayEngine.setBypass = { _ in }
      $0.simplePlayEngine.playbackStateChanges = { playbackStateChanges }
    }

    await store.send(.connectEffect(AVAudioUnitDelay(), .sample1)) {
      $0.isEnabled = true
    }
    await store.send(.playButtonTapped) {
      $0.isPlaying = true
    }
    await store.send(.bypassButtonTapped) {
      $0.isBypassed = true
    }

    // The engine stops on its own, such as after an audio interruption, so the play and bypass buttons reset.
    continuation.yield(false)
    await store.receive(\.playbackStateChanged, false) {
      $0.isPlaying = false
      $0.isBypassed = false
    }

    continuation.finish()
    await store.finish()
  }

  @Test func connectEffectBadSampleLoop() async throws {
    var stopCalled = false
    let store = TestStore(initialState: EngineFeature.State.init()) {
      EngineFeature()
    } withDependencies: {
      $0.simplePlayEngine.stop = { stopCalled = true }
      $0.simplePlayEngine.setSampleLoop = { _ in false }
      $0.simplePlayEngine.connectEffect = { _ in }
    }

    let audioUnit = AVAudioUnitDelay()
    let sampleLoop: SampleLoop = .sample1

    await store.send(.connectEffect(audioUnit, sampleLoop))

    #expect(stopCalled)
  }

  @Test func connectEffectSetSampleLoopThrown() async throws {
    var stopCalled = false
    let store = TestStore(initialState: EngineFeature.State.init()) {
      EngineFeature()
    } withDependencies: {
      $0.simplePlayEngine.stop = { stopCalled = true }
      $0.simplePlayEngine.setSampleLoop = { _ in throw AudioUnitLoaderError.componentNotFound }
      $0.simplePlayEngine.connectEffect = { _ in }
    }

    let audioUnit = AVAudioUnitDelay()
    let sampleLoop: SampleLoop = .sample1

    await store.send(.connectEffect(audioUnit, sampleLoop))

    #expect(stopCalled)
  }
}
