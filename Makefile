.PHONY: help build build-app build-prod run test sign-check clean

help:
	@echo "Targets:"
	@echo "  make build      - Compile Swift package"
	@echo "  make build-app  - Build dist/AuthTrustIndicator.app"
	@echo "  make build-prod - Build, sign (Developer ID), notarize, and staple app"
	@echo "  make run        - Build and launch app bundle"
	@echo "  make test       - Run unit tests"
	@echo "  make sign-check - Show app signature details"
	@echo "  make clean      - Clean SwiftPM and dist artifacts"

build:
	swift build

build-app:
	./scripts/build_app.sh

build-prod:
	./scripts/build_prod.sh

run:
	./scripts/run_app.sh

test:
	swift test

sign-check:
	codesign -dv --verbose=2 dist/AuthTrustIndicator.app

clean:
	swift package clean
	rm -rf dist
