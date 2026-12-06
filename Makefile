PLATFORM_IOS = iOS Simulator,name=iPad mini (A20 Pro)
IOS_SIM = 4DF1AA75-A2F8-4E1A-AF15-154F8671CBBC
PLATFORM_MACOS = macOS
SCHEME = auv3-support-Package
XCCOV = xcrun xccov view --report --only-targets
COV = coverage
WORKSPACE = $(PWD)/.workspace
BUILD_FLAGS = -skipMacroValidation \
	      -skipPackagePluginValidation \
	      -enableCodeCoverage YES \
	      -collect-test-diagnostics never \
	      -scheme $(SCHEME) \
	      -clonedSourcePackagesDirPath "$(WORKSPACE)"

ifeq ($(GITHUB_ENV),)
XCB = | xcbeautify --renderer github-actions
endif

default: report

report: percentage-iOS percentage-macOS
	@if [[ -n "$$GITHUB_ENV" ]]; then \
          echo "PERCENTAGE=$$(< percentage_iOS.txt)" >> $$GITHUB_ENV; \
	fi

percentage-iOS: coverage-iOS
	awk '/ AUv3Shared / { print $$4 }' $(COV)/coverage_iOS.txt > $(COV)/percentage_iOS.txt
	echo "iOS Coverage Pct:"
	cat coverage/percentage_iOS.txt

percentage-macOS: coverage-macOS
	awk '/ AUv3Shared / { print $$4 }' $(COV)/coverage_macOS.txt > $(COV)/percentage_macOS.txt
	echo "macOS Coverage Pct:"
	cat $(COV)/percentage_macOS.txt

coverage-iOS: test-iOS
	-mkdir coverage
	$(XCCOV) $(PWD)/.DerivedData-iOS/Logs/Test/*.xcresult > $(COV)/coverage_iOS.txt
	echo "iOS Coverage:"
	cat $(COV)/coverage_iOS.txt

coverage-macOS: test-macOS
	-mkdir coverage
	$(XCCOV) $(PWD)/.DerivedData-macOS/Logs/Test/*.xcresult > $(COV)/coverage_macOS.txt
	echo "macOS Coverage:"
	cat $(COV)/coverage_macOS.txt

test-iOS:
	rm -rf "$(PWD)/.DerivedData-iOS"
	USE_UNSAFE_FLAGS="1" set -o pipefail && xcodebuild test \
		$(BUILD_FLAGS) \
		-derivedDataPath "$(PWD)/.DerivedData-iOS" \
		-destination platform="$(PLATFORM_IOS)" \
		| xcbeautify --renderer github-actions

test-macOS:
	rm -rf "$(PWD)/.DerivedData-macOS"
	USE_UNSAFE_FLAGS="1" set -o pipefail && xcodebuild test \
		$(BUILD_FLAGS) \
		-derivedDataPath "$(PWD)/.DerivedData-macOS" \
		-destination platform="$(PLATFORM_MACOS)" \
		| xcbeautify --renderer github-actions

.PHONY: report test-iOS test-macOS coverage-iOS coverage-macOS coverage-iOS percentage-macOS percentage-iOS

clean:
	-rm -rf $(PWD)/.DerivedData-macOS $(PWD)/.DerivedData-iOS coverage
