.PHONY: help build build-app run test clean

help:
	@echo "Targets:"
	@echo "  make build      - Compile Swift package"
	@echo "  make build-app  - Build dist/AuthTrustIndicator.app"
	@echo "  make run        - Build and launch app bundle"
	@echo "  make test       - Run unit tests"
	@echo "  make clean      - Clean SwiftPM and dist artifacts"

build:
	swift build

build-app:
	./scripts/build_app.sh

run:
	./scripts/run_app.sh

test:
	swift test

clean:
	swift package clean
	rm -rf dist
