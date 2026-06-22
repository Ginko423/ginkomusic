.PHONY: test build project

test:
	swift run CoreTests

build:
	swift build -c release

project:
	xcodegen generate
