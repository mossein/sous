SHELL := /bin/bash

PROJECT      := Sous
SCHEME       := Sous
BUNDLE_ID    := com.mo.sous
BUILD_DIR    := build
APP_PATH     := $(BUILD_DIR)/Build/Products/Debug-iphoneos/$(PROJECT).app
APP_PATH_SIM := $(BUILD_DIR)/Build/Products/Debug-iphonesimulator/$(PROJECT).app

# devicectl uses a GUID-style identifier; xcodebuild wants the ECID-style id.
# We auto-detect both from the connected iPhone.
DEVICECTL_ID := $(shell xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && /(connected|available|paired)/ {for(i=1;i<=NF;i++) if($$i ~ /^[0-9A-F]{8}-[0-9A-F-]+$$/) {print $$i; exit}}')
BUILD_DEST_ID := $(shell xcrun xctrace list devices 2>&1 | awk -F'[()]' '/iPhone/ && !/Simulator/ && !/^==/ {print $$(NF-1); exit}')

# Auto-detect signing team from the matching provisioning profile (preferred),
# falling back to the first Apple Development identity in the keychain.
PROFILES_DIR := $(HOME)/Library/Developer/Xcode/UserData/Provisioning Profiles
TEAM := $(shell tmp=$$(mktemp); team=""; \
  for p in "$(PROFILES_DIR)"/*.mobileprovision; do \
    [ -f "$$p" ] || continue; \
    security cms -D -i "$$p" > "$$tmp" 2>/dev/null || continue; \
    /usr/libexec/PlistBuddy -c "Print :Entitlements:application-identifier" "$$tmp" 2>/dev/null | grep -q "$(BUNDLE_ID)$$" || continue; \
    team=$$(/usr/libexec/PlistBuddy -c "Print :TeamIdentifier:0" "$$tmp" 2>/dev/null); \
    [ -n "$$team" ] && break; \
  done; \
  rm -f "$$tmp"; echo "$$team")
ifeq ($(TEAM),)
TEAM := $(shell security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" | head -1 | sed -E 's/.*\(([A-Z0-9]+)\).*/\1/')
endif

.PHONY: help gen build build-sim install run logs clean resign doctor

help:
	@echo "Sous - terminal-only build flow"
	@echo ""
	@echo "  make gen        Regenerate Sous.xcodeproj from project.yml"
	@echo "  make build      Build for connected iPhone (UDID auto-detected)"
	@echo "  make build-sim  Build for iOS Simulator"
	@echo "  make install    Install .app onto the connected iPhone"
	@echo "  make run        Launch Sous on the connected iPhone"
	@echo "  make logs       Stream device console for Sous"
	@echo "  make resign     Re-sign + reinstall (free Apple Dev team 7-day cycle)"
	@echo "  make doctor     Print detected device UDID and signing team"
	@echo "  make clean      Wipe build/ and regenerated project"
	@echo ""

doctor:
	@echo "devicectl ID    : $(DEVICECTL_ID)"
	@echo "xcodebuild ID   : $(BUILD_DEST_ID)"
	@echo "Signing team    : $(TEAM)"
	@xcodebuild -version
	@xcodegen --version

gen:
	xcodegen generate

build: gen
	@if [ -z "$(BUILD_DEST_ID)" ]; then echo "No iPhone detected. Plug it in and trust this Mac."; exit 1; fi
	@if [ -z "$(TEAM)" ]; then echo "No Apple Development signing identity found in keychain."; exit 1; fi
	xcodebuild \
	  -project $(PROJECT).xcodeproj \
	  -scheme $(SCHEME) \
	  -configuration Debug \
	  -destination "id=$(BUILD_DEST_ID)" \
	  -derivedDataPath $(BUILD_DIR) \
	  -allowProvisioningUpdates \
	  DEVELOPMENT_TEAM=$(TEAM) \
	  build

build-sim: gen
	xcodebuild \
	  -project $(PROJECT).xcodeproj \
	  -scheme $(SCHEME) \
	  -configuration Debug \
	  -destination 'generic/platform=iOS Simulator' \
	  -derivedDataPath $(BUILD_DIR) \
	  build

install:
	@if [ -z "$(DEVICECTL_ID)" ]; then echo "No iPhone detected."; exit 1; fi
	@if [ ! -d "$(APP_PATH)" ]; then echo "App not built yet. Run: make build"; exit 1; fi
	xcrun devicectl device install app --device $(DEVICECTL_ID) "$(APP_PATH)"

run:
	@if [ -z "$(DEVICECTL_ID)" ]; then echo "No iPhone detected."; exit 1; fi
	xcrun devicectl device process launch --device $(DEVICECTL_ID) $(BUNDLE_ID)

logs:
	@if [ -z "$(DEVICECTL_ID)" ]; then echo "No iPhone detected."; exit 1; fi
	xcrun devicectl device console --device $(DEVICECTL_ID) | grep -i sous

resign: build install run
	@echo "Re-signed + reinstalled. Good for ~7 days on a free Apple Dev team."

clean:
	rm -rf $(BUILD_DIR) $(PROJECT).xcodeproj
