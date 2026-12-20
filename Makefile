PLATFORM_IOS = iOS Simulator,name=iPad mini (A20 Pro)
IOS_SIM = 4DF1AA75-A2F8-4E1A-AF15-154F8671CBBC
PLATFORM_MACOS = macOS
SCHEME = auv3-support
XCCOV = xcrun xccov view --report --only-targets
COV = coverage
COV_IOS = $(COV)/iOS
COV_MACOS = $(COV)/macOS
WORKSPACE = $(PWD)/.workspace
BUILD_FLAGS = -workspace auv3-support.xcworkspace \
	      -skipMacroValidation \
	      -skipPackagePluginValidation \
	      -enableCodeCoverage YES \
	      -collect-test-diagnostics never \
	      -scheme $(SCHEME) \
	      -clonedSourcePackagesDirPath "$(WORKSPACE)"

# We *only* want xcbeautify when not running on Github so that we have the full log there and less clutter here.
ifeq ($(GITHUB_ENV),)
XCB = | xcbeautify --renderer github-actions
endif

default: report

# For now, we only run iOS tests here as macOS tests fail on Github.
report: percentage-iOS
	@if [[ -n "$$GITHUB_ENV" ]]; then \
          echo "PERCENTAGE=$$(< $(COV_IOS)/percentage.txt)" >> $$GITHUB_ENV; \
	fi

percentage-iOS: coverage-iOS
	awk -f scripts/coverage_reporter.awk -v pat='^AUv3(Component|Host|Shared)$$' \
		$(COV_IOS)/coverage.txt > $(COV_IOS)/percentage.txt
	@test -s $(COV_IOS)/percentage.txt || echo "*** empty coverage report"
	echo "iOS Coverage Pct:"
	cat $(COV_IOS)/percentage.txt

percentage-macOS: coverage-macOS
	awk -f scripts/coverage_reporter.awk -v pat='^AUv3(Component|Host|Shared)$$' \
		$(COV_MACOS)/coverage.txt > $(COV_MACOS)/percentage.txt
	@test -s $(COV_MACOS)/percentage.txt || echo "*** AUv3Shared not in macOS coverage report"
	echo "macOS Coverage Pct:"
	cat $(COV_MACOS)/percentage.txt

coverage-iOS: test-iOS
	$(XCCOV) $(COV_IOS)/TestResults.xcresult > $(COV_IOS)/coverage.txt
	echo "iOS Coverage:"
	cat $(COV_IOS)/coverage.txt

coverage-macOS: test-macOS
	$(XCCOV) $(COV_MACOS)/TestResults.xcresult > $(COV_MACOS)/coverage.txt
	echo "macOS Coverage:"
	cat $(COV_MACOS)/coverage.txt

test-iOS:
	-rm -rf "$(PWD)/.DerivedData-iOS" "$(COV_IOS)"
	-mkdir -p "$(COV_IOS)"
	xcrun xcodebuild test \
		$(BUILD_FLAGS) \
		-derivedDataPath "$(PWD)/.DerivedData-iOS" \
		-destination platform="$(PLATFORM_IOS)" \
		-resultBundlePath $(COV_IOS)/TestResults.xcresult \
		$(XCB)

test-macOS:
	-rm -rf "$(PWD)/.DerivedData-macOS" "$(COV_MACOS)"
	-mkdir -p "$(COV_MACOS)"
	xcrun xcodebuild test \
		$(BUILD_FLAGS) \
		-derivedDataPath "$(PWD)/.DerivedData-macOS" \
		-destination platform="$(PLATFORM_MACOS)" \
		-resultBundlePath $(COV_MACOS)/TestResults.xcresult \
		$(XCB)

.PHONY: report test-iOS test-macOS coverage-iOS coverage-macOS coverage-iOS percentage-macOS percentage-iOS

clean:
	-rm -rf $(PWD)/.DerivedData-macOS $(PWD)/.DerivedData-iOS coverage
