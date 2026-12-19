FLUTTER ?= flutter

ifeq ($(OS),Windows_NT)
STUDIO_PLATFORM ?= windows
else ifeq ($(shell uname -s),Darwin)
STUDIO_PLATFORM ?= macos
else
STUDIO_PLATFORM ?= linux
endif

.PHONY: build run rebenchmark

build:
	cd packages/zarvan_studio && "$(FLUTTER)" build "$(STUDIO_PLATFORM)"

run:
	cd packages/zarvan_studio && "$(FLUTTER)" run -d "$(STUDIO_PLATFORM)"

rebenchmark:
	FLUTTER="$(FLUTTER)" python3 tool/rebenchmark_bunnymark.py
