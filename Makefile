SHELL := /bin/bash
.PHONY: build test run demo
build:
	xcodebuild -project PaycheckQuest.xcodeproj -scheme PaycheckQuest -configuration Release -derivedDataPath .build/Xcode build
	@# Replace the executable inode; do not overwrite a running signed Mach-O in place.
	rm -rf PaycheckQuest.app
	cp -R .build/Xcode/Build/Products/Release/PaycheckQuest.app .
test:
	swift test --scratch-path .build/Core
run:
	open PaycheckQuest.app
demo:
	open -n PaycheckQuest.app --args --demo
