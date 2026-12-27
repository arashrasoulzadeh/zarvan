FLUTTER ?= flutter
FLUTTER_ARGS ?=

ifeq ($(OS),Windows_NT)
STUDIO_PLATFORM ?= windows
else ifeq ($(shell uname -s),Darwin)
STUDIO_PLATFORM ?= macos
else
STUDIO_PLATFORM ?= linux
endif

.PHONY: build run studio rebenchmark

build:
	cd packages/zarvan_studio && "$(FLUTTER)" build "$(STUDIO_PLATFORM)" $(FLUTTER_ARGS)

run:
	cd packages/zarvan_studio && "$(FLUTTER)" run -d "$(STUDIO_PLATFORM)" $(FLUTTER_ARGS)

studio: build
ifeq ($(STUDIO_PLATFORM),macos)
	open packages/zarvan_studio/build/macos/Build/Products/Release/zarvan_studio.app
else
	cd packages/zarvan_studio && "$(FLUTTER)" run -d "$(STUDIO_PLATFORM)" $(FLUTTER_ARGS)
endif

rebenchmark:
	FLUTTER="$(FLUTTER)" python3 tool/rebenchmark_bunnymark.py
