.PHONY: all app run clean test

CXX := clang++
BUILD_DIR := build
BIN := $(BUILD_DIR)/mimizu

APP := $(BUILD_DIR)/Mimizu.app
APP_CONTENTS := $(APP)/Contents
APP_BIN := $(APP_CONTENTS)/MacOS/mimizu
APP_ICON := $(APP_CONTENTS)/Resources/AppIcon.icns
BUNDLE_ID := com.mimizu.app
# A stable certificate keeps macOS permissions across rebuilds (see README).
SIGN_ID ?= $(shell security find-identity -p codesigning | grep -q "Mimizu Dev" && echo "Mimizu Dev" || echo -)

CXXFLAGS := -std=c++17 -O2 -Wall -Wno-unused-parameter -fobjc-arc -I. -Isrc -MMD -MP
FRAMEWORKS := -framework Cocoa -framework Vision -framework CoreGraphics -framework Carbon -framework ScreenCaptureKit -framework ApplicationServices
LIBS := -lc++ -lsqlite3 -lz

MM_SRCS := $(wildcard src/*.mm)
CPP_SRCS := $(wildcard src/*.cpp)
SWIFT_SRCS := $(wildcard src/*.swift)
OBJS := $(SWIFT_SRCS:src/%.swift=$(BUILD_DIR)/%.o) $(MM_SRCS:src/%.mm=$(BUILD_DIR)/%.o) $(CPP_SRCS:src/%.cpp=$(BUILD_DIR)/%.o)

all: $(BIN)

$(BIN): $(OBJS)
	# swiftc links, so the Swift runtime comes along.
	swiftc $(OBJS) $(FRAMEWORKS) $(LIBS) -o $(BIN)

$(BUILD_DIR)/%.o: src/%.swift | $(BUILD_DIR)
	swiftc -O -swift-version 5 -parse-as-library -module-name MimizuSwift -emit-object $< -o $@

$(BUILD_DIR)/%.o: src/%.mm | $(BUILD_DIR)
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(BUILD_DIR)/%.o: src/%.cpp | $(BUILD_DIR)
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

app: $(BIN)
	mkdir -p $(APP_CONTENTS)/MacOS $(APP_CONTENTS)/Resources
	cp $(BIN) $(APP_BIN)
	cp Info.plist $(APP_CONTENTS)/Info.plist
	$(MAKE) $(APP_ICON)
	codesign --force --deep --sign "$(SIGN_ID)" --identifier $(BUNDLE_ID) $(APP)

$(APP_ICON): assets/mimizu_icon.png
	mkdir -p $(APP_CONTENTS)/Resources
	rm -rf $(BUILD_DIR)/AppIcon.iconset
	mkdir -p $(BUILD_DIR)/AppIcon.iconset
	sips -z 16 16     assets/mimizu_icon.png --out $(BUILD_DIR)/AppIcon.iconset/icon_16x16.png > /dev/null
	sips -z 32 32     assets/mimizu_icon.png --out $(BUILD_DIR)/AppIcon.iconset/icon_16x16@2x.png > /dev/null
	sips -z 32 32     assets/mimizu_icon.png --out $(BUILD_DIR)/AppIcon.iconset/icon_32x32.png > /dev/null
	sips -z 64 64     assets/mimizu_icon.png --out $(BUILD_DIR)/AppIcon.iconset/icon_32x32@2x.png > /dev/null
	sips -z 128 128   assets/mimizu_icon.png --out $(BUILD_DIR)/AppIcon.iconset/icon_128x128.png > /dev/null
	sips -z 256 256   assets/mimizu_icon.png --out $(BUILD_DIR)/AppIcon.iconset/icon_128x128@2x.png > /dev/null
	sips -z 256 256   assets/mimizu_icon.png --out $(BUILD_DIR)/AppIcon.iconset/icon_256x256.png > /dev/null
	sips -z 512 512   assets/mimizu_icon.png --out $(BUILD_DIR)/AppIcon.iconset/icon_256x256@2x.png > /dev/null
	cp assets/mimizu_icon.png $(BUILD_DIR)/AppIcon.iconset/icon_512x512@2x.png
	iconutil -c icns $(BUILD_DIR)/AppIcon.iconset -o $(APP_ICON)
	rm -rf $(BUILD_DIR)/AppIcon.iconset

run: app
	./$(APP_BIN)

clean:
	rm -rf $(BUILD_DIR)

# Portable lookup tests (no macOS frameworks needed).
test: | $(BUILD_DIR)
	$(CXX) -std=c++17 -Wall -I. -Isrc tests/lookup_test.cpp src/Dictionary.cpp src/Deinflector.cpp src/Lookup.cpp src/Importer.cpp src/Layout.cpp -lsqlite3 -lz -o $(BUILD_DIR)/lookup_test
	./$(BUILD_DIR)/lookup_test

-include $(OBJS:.o=.d)
