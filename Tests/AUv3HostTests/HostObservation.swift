import AVFoundation
import ComposableArchitecture
import Observation
import Synchronization
import Testing
@testable import AUv3Host

@Test @MainActor func loaderStateNotifiesObservers() {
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
