# On the Mac where this was written, other projects build too, so the heavy commands take turns. Elsewhere there is
# no such file, and nothing waits.
TURNS := $(HOME)/Projects/.heavy-job.lock
LOCK := $(if $(wildcard $(TURNS)),lockf -k -t 7200 $(TURNS))

SIMULATOR := iPhone 17

.PHONY: help next test app speaker pictures verify

help:
	@echo "make next     the slices that are ready to build"
	@echo "make test     package tests, no simulator"
	@echo "make app      the phone app and its interface tests, on one simulator"
	@echo "make speaker  builds the Mac app, and doesn't start it"
	@echo "make pictures the window of the Mac app as files in build/pictures, without starting it"
	@echo "make verify   everything that exists so far"

next:
	@python3 scripts/next.py PLAN.md PROGRESS.md

test:
	@python3 scripts/test_next.py
	@$(LOCK) swift test

# One lock for the whole run. The simulator is shut down at the end, also after a failure,
# but not when it was running before: then somebody else is using it.
app:
	@cd Apps/Phone && xcodegen generate --quiet
	@rm -rf build/Phone.xcresult
	@$(LOCK) bash -c 'xcrun simctl list devices booted | grep -qF "$(SIMULATOR) (" || \
		trap "xcrun simctl shutdown \"$(SIMULATOR)\" 2>/dev/null" EXIT; \
		xcodebuild test -project Apps/Phone/Roomfader.xcodeproj -scheme Roomfader \
		-destination "platform=iOS Simulator,name=$(SIMULATOR)" -parallel-testing-enabled NO \
		-derivedDataPath build/DerivedData -resultBundlePath build/Phone.xcresult'

# Only a person starts the app, because it asks for Bluetooth and plays music.
speaker:
	@cd Apps/Speaker && xcodegen generate --quiet
	@$(LOCK) xcodebuild build -quiet -project Apps/Speaker/RoomfaderSpeaker.xcodeproj -scheme RoomfaderSpeaker \
		-destination "platform=macOS,arch=$(shell uname -m)" -derivedDataPath build/DerivedData

pictures:
	@PICTURES=build/pictures $(LOCK) swift test --filter PictureTests

verify: test app speaker
