.PHONY: all run clean

CXX := clang++
BUILD_DIR := build
BIN := $(BUILD_DIR)/mimizu

CXXFLAGS := -std=c++17 -O2 -Wall -Wno-unused-parameter -fobjc-arc -I. -Isrc
FRAMEWORKS := -framework Cocoa -framework Vision -framework CoreGraphics -framework Carbon -framework ScreenCaptureKit

MM_SRCS := $(wildcard src/*.mm)
CPP_SRCS := $(wildcard src/*.cpp)
OBJS := $(MM_SRCS:src/%.mm=$(BUILD_DIR)/%.o) $(CPP_SRCS:src/%.cpp=$(BUILD_DIR)/%.o)

all: $(BIN)

$(BIN): $(OBJS)
	$(CXX) $(OBJS) $(FRAMEWORKS) -o $(BIN)

$(BUILD_DIR)/%.o: src/%.mm | $(BUILD_DIR)
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(BUILD_DIR)/%.o: src/%.cpp | $(BUILD_DIR)
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

run: $(BIN)
	./$(BIN)

clean:
	rm -rf $(BUILD_DIR)
