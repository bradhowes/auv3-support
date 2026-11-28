#pragma once

#import <AudioToolbox/AudioToolbox.h>
#import <string>
#import <swift/bridging>

#import <DSPHeaders/EventProcessor.hpp>
#import <DSPHeaders/IntrusiveReferenceCounted.hpp>
#import "DSPHeaders/Parameters/Float.hpp"
#import <DSPHeaders/TypeErasedKernel.hpp>

#import "AUv3Demo_ParameterAddress.h"

/**
 The audio processing kernel that generates a "gain" effect by scaling the samples of an audio signal.

 Most of the plumbing and state management is handle by the `EventProcessor` template base class. However, due to
 current limitations in Swift/C++ interoperability, public base class methods are not visible to Swift, so there are
 several methods in this class that just call to the base class even though this is not necessary in C++-only code.

 An additional base class `IntrusiveReferenceCounted` injects an atomic reference counter that Swift/C++ interop uses to
 manage the lifetime of an instance of this class. When the reference count goes to zero, the instance will be
 automatically freed. We treat the kernel as a reference type in order to allow it to be created outside of the
 audio unit and passed into it during construction, and Swift will handle its destruction when the audio unit no longer
 exists.
 */
class SWIFT_SHARED_REFERENCE(_AUv3Demo_Kernel_retain, _AUv3Demo_Kernel_release) AUv3Demo_Kernel :
public DSPHeaders::EventProcessor<AUv3Demo_Kernel>,
public DSPHeaders::IntrusiveReferenceCounted<AUv3Demo_Kernel>
{
public:
  using super = DSPHeaders::EventProcessor<AUv3Demo_Kernel>;
  using refcount = DSPHeaders::IntrusiveReferenceCounted<AUv3Demo_Kernel>;
  friend super;

  /**
   Factory method to cread a new Kernel instance. Done this way to make a reference-counted 'class' instance in Swift.

   @param name the name to use for logging inside the kernel
   */
  SWIFT_RETURNS_RETAINED static AUv3Demo_Kernel* _Nonnull make(std::string name) noexcept {
    // DSPHeaders::ValidatedKernel<AUv3Demo_Kernel> _;
    return new AUv3Demo_Kernel(name);
  }

  /**
   Update kernel and buffers to support the given format and channel count. Part of the `AudioRenderer` prototype API.

   @param busCount the number of busses to support
   @param format the audio format to render
   @param maxFramesToRender the maximum number of samples we will be asked to render in one go
   */
  inline void setRenderingFormat(NSInteger busCount, AVAudioFormat* _Nonnull format,
                                 AUAudioFrameCount maxFramesToRender) {
    super::setRenderingFormat(busCount, format, maxFramesToRender);
  }

  /**
   Rendering is stopped. Free any allocated render resources.

   Part of the `AudioRenderer` prototype API. Replicated here due to Swift/C++ interop limitation.
   */
  inline void deallocateRenderResources() { super::deallocateRenderResources(); }

  /**
   @return the bypass state.

   Part of the `AudioRenderer` prototype API. Attempt to satisfy it via `SWIFT_COMPUTED_PROPERTY` generates a Swift
   compiler crash.
   */
  inline bool getBypass() const noexcept { return super::isBypassed(); }

  /**
   Set the bypass state.

   Part of the `AudioRenderer` prototype API. Attempt to satisfy it via `SWIFT_COMPUTED_PROPERTY` generates a Swift
   compiler crash.

   @param value new bypass value
   */
  inline void setBypass(bool value) noexcept { super::setBypass(value); }

  /**
   Create a type-erased value used to connect our `processAndRender` to the `AUAudioUnit::internalRenderBlock`
   attribute.

   Part of the `AudioRenderer` prototype API. Attempts to satisfy it via a routine like `getParameterValueObserverBlock`
   below fail due to type mismatch between Swift and C++ that I was unable to overcome. This workaround type erases this
   kernel while still providing access to our `processAndRender` method and its typed parameters. Another C++ class
   takes this value and uses it inside the block returned in the `AUInternalRenderBlock` block obtained from the
   `AudioUnitAdapter::internalRenderBlock` attribute.

   @returns `TypeErasedKernel` instance
   */
  inline DSPHeaders::TypeErasedKernel bridge() {
    using namespace std::placeholders;
    return DSPHeaders::TypeErasedKernel(std::bind(&AUv3Demo_Kernel::processAndRender, this, _1, _2, _3, _4, _5, _6));
  }

  /**
   Entry point for rendering processing of this kernel.

   Parameter ramps in `EventProcessor` advance once per render call, so `gain_.frameValue()` is constant for a whole
   block. Applying it as-is would change the gain in steps at block boundaries, which is audible as zipper noise. Instead,
   interpolate per frame from the gain used at the end of the previous block to the current value, so the gain moves
   smoothly across the block.

   When the host renders without a `pullInputBlock`, `EventProcessor` passes input buffers whose pointers are all null.
   There is nothing to scale in that case, so the output is silence.
   */
  void doRendering(NSInteger, DSPHeaders::BusBuffers ins, DSPHeaders::BusBuffers outs, AUAudioFrameCount frameCount) noexcept {
    auto startGain = lastGain_;
    auto endGain = gain_.frameValue();
    lastGain_ = endGain;

    if (ins.size() == 0 || ins[0] == nullptr) [[unlikely]] {
      outs.clear(frameCount);
      return;
    }

    if (startGain == endGain) {
      for (auto channelIndex = 0; channelIndex < ins.size(); ++channelIndex) {
        auto in = ins[channelIndex];
        auto out = outs[channelIndex];
        for (auto frameIndex = 0; frameIndex < frameCount; ++frameIndex) {
          out[frameIndex] = in[frameIndex] * endGain;
        }
      }
      return;
    }

    // Reach `endGain` exactly on the last frame of the block.
    auto step = (endGain - startGain) / AUValue(frameCount);
    for (auto channelIndex = 0; channelIndex < ins.size(); ++channelIndex) {
      auto in = ins[channelIndex];
      auto out = outs[channelIndex];
      for (auto frameIndex = 0; frameIndex < frameCount; ++frameIndex) {
        out[frameIndex] = in[frameIndex] * (startGain + step * AUValue(frameIndex + 1));
      }
    }
  }

  /**
   Get the AUParameterTree observer block for updating values in the tree.

   Part of the `AudioRenderer` prototype API.

   @returns AUImplementorValueObserver block
   */
  inline AUImplementorValueObserver _Nonnull getParameterValueObserverBlock() {
    return ^(AUParameter* parameter, AUValue value) {
      os_log_info(log_, "setParameterValue - %d %f", int(parameter.address), value);
      setParameterValue(parameter.address, value);
    };
  }

  /**
   Get the AUParameterTree provider block for fetching parameter values from the tree.

   Part of the `AudioRenderer` prototype API.

   @returns AUImplementorValueProvider block
   */
  inline AUImplementorValueProvider _Nonnull getParameterValueProviderBlock() {
    return ^AUValue(AUParameter* parameter) {
      os_log_info(log_, "getParameterValue - %d", int(parameter.address));
      return getParameterValue(parameter.address);
    };
  }

private:

  /**
   Constructor for new instance. Creation is restricted to the `make` factory method above.

   Set runtime constants and register runtime parameters.

   @param name the name to use for logging inside the kernel
   */
  inline AUv3Demo_Kernel(std::string name) noexcept
  : super(name), refcount(), name_{name}
  {
    os_log_debug(log_, "constructor");
    registerParameters({gain_});
  }

  AUv3Demo_Kernel(const AUv3Demo_Kernel&) = delete;

  /**
   Notification from `EventProcessor` that rendering has started or stopped. Any ramp is cancelled at this point, so
   start the next block at the current gain instead of interpolating from a stale value.

   @param rendering true if rendering has started
   */
  void doRenderingStateChanged(bool rendering) noexcept { lastGain_ = gain_.frameValue(); }

  DSPHeaders::Parameters::Float gain_{AUv3Demo_ParameterAddress::gain};

  /// The gain applied to the last frame of the previous block. Only used by the render thread or when not rendering.
  AUValue lastGain_{gain_.frameValue()};

  std::string name_;
};

void _AUv3Demo_Kernel_retain(AUv3Demo_Kernel* _Nonnull obj) noexcept;
void _AUv3Demo_Kernel_release(AUv3Demo_Kernel* _Nonnull obj) noexcept;
