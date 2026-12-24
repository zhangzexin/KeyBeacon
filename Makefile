APP_PATH := dist/KeyBeacon.app

.PHONY: build test app dmg run clean

build:
	swift build

test:
	./scripts/run-tests.sh

app:
	./scripts/build-app.sh

dmg: app
	./scripts/package-dmg.sh

run: app
	open $(APP_PATH)

clean:
	rm -rf .build dist
