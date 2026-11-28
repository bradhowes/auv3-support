// Copyright © 2025 Brad Howes. All rights reserved.

import AUv3Shared
import AVFoundation

/**
 The loops that are available.
 */
public enum SampleLoop: String {
  case sample1 = "sample1.wav"
  case sample2 = "sample2.caf"
}

/**
 Wrapper around AVAudioEngine that manages its wiring with an AVAudioUnit instance.

 All engine state is only touched on `stateChangeQueue`, a serial queue. This keeps graph changes from racing with
 starting or stopping the engine: for instance, a `stop()` followed by `connectEffect` always stops the engine before
 the graph is rewired. Starting and stopping are asynchronous so that the caller does not wait on audio hardware, while
 wiring changes are synchronous so that callers see their result.
 */
public final class SimplePlayEngine: @unchecked Sendable {

  private let engine = AVAudioEngine()
  private let player = AVAudioPlayerNode()
  private let stateChangeQueue = DispatchQueue(
    label: "SimplePlayEngine.stateChangeQueue",
    attributes: [],
    autoreleaseFrequency: .inherit,
    target: DispatchQueue.global(qos: .userInitiated)
  )

  // The following are only accessed on `stateChangeQueue`.

  private var activeEffect: AVAudioUnit?
  private var buffer: AVAudioPCMBuffer?
  /// True if user commanded engine to play audio loop. Playback follows this, including after the engine is stopped by
  /// a configuration change or an audio interruption.
  private var isPlaying: Bool = false
  private var isSessionActive: Bool = false
  /// Subscribers to `playbackStateChanges()`.
  private var playbackStateContinuations: [UUID: AsyncStream<Bool>.Continuation] = [:]

  private var notificationObservers: [NSObjectProtocol] = []

  public var isConnected: Bool { stateChangeQueue.sync { activeEffect != nil } }

  /// True if the audio engine is running. Waits for any pending start or stop to finish.
  var isRunning: Bool { stateChangeQueue.sync { engine.isRunning } }

  private var maximumFramesToRender: AUAudioFrameCount { engine.mainMixerNode.auAudioUnit.maximumFramesToRender }

  /**
   Create new audio processing setup, with an audio file player for a signal source.
   */
  public init() {
    log.info("init BEGIN")
    engine.attach(player)
    observeNotifications()
    log.info("init END")
  }

  deinit {
    notificationObservers.forEach { NotificationCenter.default.removeObserver($0) }
    playbackStateContinuations.values.forEach { $0.finish() }
  }

  /**
   Obtain a stream of playback state changes that the engine makes on its own, such as stopping because the engine
   failed to start or because an audio interruption ended without permission to resume. Changes requested through
   `start`, `stop`, or `startStop` are not reported since the caller already knows about them.

   - returns: stream that yields the new playback state
   */
  public func playbackStateChanges() -> AsyncStream<Bool> {
    let (stream, continuation) = AsyncStream.makeStream(of: Bool.self, bufferingPolicy: .bufferingNewest(1))
    let id = UUID()
    continuation.onTermination = { [weak self] _ in
      guard let self else { return }
      self.stateChangeQueue.async { self.playbackStateContinuations[id] = nil }
    }
    stateChangeQueue.sync { playbackStateContinuations[id] = continuation }
    return stream
  }

  /**
   Setup to play the given sample loop.

   - parameter sampleLoop: the audio resource to play
   */
  public func setSampleLoop(_ sampleLoop: SampleLoop) throws -> Bool {
    log.info("setSampleLoop BEGIN - \(sampleLoop)")
    if let file = try AVAudioFile.from(name: sampleLoop.rawValue, bundle: Bundle.module) {
      return try setSampleLoopFile(file)
    }
    log.info("setSampleLoop END - sampleLoop file not found")
    return false
  }

  func setSampleLoopFile(_ file: AVAudioFile) throws -> Bool {
    log.info("setSampleLoopFile BEGIN")
    if let buffer = try file.load() {
      log.info("setSampleLoopFile END - loaded from file")
      setSampleLoopBuffer(buffer)
      return true
    }
    log.info("setSampleLoopFile END - failed to load from file")
    return false
  }

  func setSampleLoopBuffer(_ buffer: AVAudioPCMBuffer) {
    log.info("setSampleLoopBuffer BEGIN")
    stateChangeQueue.sync {
      self.buffer = buffer
      wireAudioPath()
    }
    log.info("setSampleLoopBuffer END")
  }
}

extension SimplePlayEngine {

  /**
   Install an effect AudioUnit between an audio source and the main output mixer. A previously installed effect is
   removed from the engine.

   - parameter audioUnit: the audio unit to install
   - parameter completion: closure to call when finished
   */
  public func connectEffect(audioUnit: AVAudioUnit, completion: @escaping ((Bool) -> Void) = {_ in}) {
    log.info("connectEffect BEGIN")
    let ok = stateChangeQueue.sync {
      if let previous = activeEffect, previous !== audioUnit {
        stopEngine()
        engine.detach(previous)
      }
      activeEffect = audioUnit
      return wireAudioPath()
    }
    completion(ok)
    log.info("connectEffect END")
  }

  /**
   Start playback of the audio file player.
   */
  public func start() {
    log.info("start BEGIN")
    stateChangeQueue.async {
      self.activeEffect?.auAudioUnit.shouldBypassEffect = false
      self.isPlaying = true
      self.updatePlayback()
    }
    log.info("start END")
  }

  /**
   Stop playback of the audio file player.
   */
  public func stop() {
    log.info("stop BEGIN")
    stateChangeQueue.async {
      self.isPlaying = false
      self.updatePlayback()
    }
    log.info("stop END")
  }

  /**
   Toggle the playback of the audio file player.

   - returns: state of the player
   */
  public func startStop() -> Bool {
    log.info("startStop BEGIN")
    // Decide the new state synchronously so that it can be returned, but leave the actual start or stop to happen
    // asynchronously on the queue like `start` and `stop` do.
    let isPlaying = stateChangeQueue.sync {
      self.isPlaying.toggle()
      if self.isPlaying {
        self.activeEffect?.auAudioUnit.shouldBypassEffect = false
      }
      stateChangeQueue.async { self.updatePlayback() }
      return self.isPlaying
    }
    log.info("startStop END - \(isPlaying)")
    return isPlaying
  }

  public func setBypass(_ bypass: Bool) {
    log.info("setBypass BEGIN - \(bypass)")
    stateChangeQueue.async {
      self.activeEffect?.auAudioUnit.shouldBypassEffect = bypass
    }
    log.info("setBypass END")
  }
}

// MARK: - Queue-only operations

extension SimplePlayEngine {

  /**
   Connect the player to the main mixer, by way of the active effect if there is one. The engine is stopped while the
   graph changes, and playback resumes afterwards if it was requested.

   - returns: true if wired, false if there is no sample buffer to play yet
   */
  @discardableResult
  private func wireAudioPath() -> Bool {
    dispatchPrecondition(condition: .onQueue(stateChangeQueue))
    log.info("wireAudioPath BEGIN")
    guard let buffer else {
      log.info("wireAudioPath END - no sample buffer yet")
      return false
    }

    stopEngine()
    engine.disconnectNodeOutput(player)

    if let activeEffect {
      log.info("connection audio unit to engine")
      if activeEffect.engine == nil {
        // The maximum frame count can only change while render resources are not allocated.
        let audioUnit = activeEffect.auAudioUnit
        if audioUnit.renderResourcesAllocated {
          audioUnit.deallocateRenderResources()
        }
        audioUnit.maximumFramesToRender = maximumFramesToRender
        engine.attach(activeEffect)
      } else {
        engine.disconnectNodeOutput(activeEffect)
      }
      engine.connect(player, to: activeEffect, format: buffer.format)
      engine.connect(activeEffect, to: engine.mainMixerNode, format: buffer.format)
    } else {
      log.info("no audio unit to wire")
      engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
    }

    engine.prepare()
    updatePlayback()

    log.info("wireAudioPath END")
    return true
  }

  /**
   Make the engine and player match `isPlaying`. Safe to call repeatedly, and used to recover after the engine is
   stopped by something else.
   */
  private func updatePlayback() {
    dispatchPrecondition(condition: .onQueue(stateChangeQueue))
    log.info("updatePlayback BEGIN - \(self.isPlaying)")

    guard isPlaying else {
      stopEngine()
      updateAudioSession(active: false)
      log.info("updatePlayback END - stopped")
      return
    }

    guard let buffer else {
      log.info("updatePlayback END - no sample buffer yet")
      return
    }

    if !engine.isRunning {
      updateAudioSession(active: true)
      do {
        try engine.start()
      } catch {
        log.error("updatePlayback END - could not start engine: \(error)")
        updateAudioSession(active: false)
        playbackStopped()
        return
      }
    }

    if !player.isPlaying {
      // Let the player repeat the buffer itself. Rescheduling from a completion handler leaves a gap at the loop point.
      player.scheduleBuffer(buffer, at: nil, options: .loops)
      player.prepare(withFrameCount: maximumFramesToRender)
      player.play()
    }

    log.info("updatePlayback END - playing")
  }

  /// Record that playback stopped without being asked to, and tell subscribers so that they can update.
  private func playbackStopped() {
    dispatchPrecondition(condition: .onQueue(stateChangeQueue))
    guard isPlaying else { return }
    isPlaying = false
    playbackStateContinuations.values.forEach { $0.yield(false) }
  }

  /// Stop the player and engine without changing `isPlaying`. Stopping the player also drops its scheduled buffers.
  private func stopEngine() {
    dispatchPrecondition(condition: .onQueue(stateChangeQueue))
    player.stop()
    if engine.isRunning {
      engine.stop()
    }
  }

  private func updateAudioSession(active: Bool) {
    dispatchPrecondition(condition: .onQueue(stateChangeQueue))
    guard active != isSessionActive else { return }
    log.info("updateAudioSession BEGIN - \(active)")
#if os(iOS)
    let session = AVAudioSession.sharedInstance()
    do {
      if active {
        try session.setCategory(.playback, mode: .default, options: [])
      }
      try session.setActive(active)
    } catch {
      log.error("updateAudioSession END - could not set audio session active \(active): \(error)")
      return
    }
#endif // os(iOS)
    isSessionActive = active
    log.info("updateAudioSession END")
  }
}

// MARK: - Recovery

extension SimplePlayEngine {

  /**
   Handle a change in the audio hardware configuration, such as a new output route or sample rate. The engine stops
   itself when this happens, so restart playback if it was requested.
   */
  func engineConfigurationChanged() {
    stateChangeQueue.async {
      log.info("engine configuration changed")
      self.stopEngine()
      self.updatePlayback()
    }
  }

  private func observeNotifications() {
    let center = NotificationCenter.default

    notificationObservers.append(
      center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
        self?.engineConfigurationChanged()
      }
    )

#if os(iOS)
    // Another app or a phone call can interrupt audio. Resume when the system says it is appropriate.
    notificationObservers.append(
      center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
        guard let self,
              let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue)
        else {
          return
        }
        let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsValue).contains(.shouldResume)
        self.stateChangeQueue.async {
          switch type {
          case .began:
            log.info("audio interruption began")
            self.stopEngine()
            self.isSessionActive = false
          case .ended:
            log.info("audio interruption ended - shouldResume: \(shouldResume)")
            if shouldResume {
              self.updatePlayback()
            } else {
              self.playbackStopped()
            }
          @unknown default:
            break
          }
        }
      }
    )
#endif // os(iOS)
  }
}

private let log = Logger(category: "SimplePlayEngine")
