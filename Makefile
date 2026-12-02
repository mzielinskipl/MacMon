APP_NAME   := MacMon
BUNDLE_ID  := local.macmon.MacMon
BUILD_APP  := build/$(APP_NAME).app
INSTALL_APP := /Applications/$(APP_NAME).app

.PHONY: help build run install stop uninstall clean dump

help:
	@echo "make build      Build $(BUILD_APP)"
	@echo "make run        Build and run from build/ (for testing)"
	@echo "make install    Build, copy to /Applications and start it"
	@echo "make stop       Quit the running app"
	@echo "make uninstall  Stop, remove the login item, the app and its settings"
	@echo "make dump       Print one CPU/memory/disk reading"
	@echo "make clean      Delete build output"

build:
	swift build -c release
	rm -rf "$(BUILD_APP)"
	mkdir -p "$(BUILD_APP)/Contents/MacOS"
	cp "$$(swift build -c release --show-bin-path)/$(APP_NAME)" "$(BUILD_APP)/Contents/MacOS/$(APP_NAME)"
	cp Resources/Info.plist "$(BUILD_APP)/Contents/Info.plist"
	codesign --force --sign - "$(BUILD_APP)"
	@echo "Built $(BUILD_APP)"

run: build stop
	open "$(BUILD_APP)"

install: build stop
	rm -rf "$(INSTALL_APP)"
	cp -R "$(BUILD_APP)" "$(INSTALL_APP)"
	open "$(INSTALL_APP)"
	@echo "Installed $(INSTALL_APP). Tick 'Launch at login' in its menu to start it at login."

stop:
	@if pgrep -x $(APP_NAME) >/dev/null; then \
		pkill -x $(APP_NAME); \
		while pgrep -x $(APP_NAME) >/dev/null; do sleep 0.2; done; \
		echo "Stopped $(APP_NAME)"; \
	else \
		echo "$(APP_NAME) is not running"; \
	fi

uninstall: stop
	@if [ -x "$(INSTALL_APP)/Contents/MacOS/$(APP_NAME)" ]; then \
		"$(INSTALL_APP)/Contents/MacOS/$(APP_NAME)" --remove-login-item; \
	fi
	rm -rf "$(INSTALL_APP)"
	@defaults delete $(BUNDLE_ID) 2>/dev/null || true
	@echo "Uninstalled $(APP_NAME)"

dump: build
	"$(BUILD_APP)/Contents/MacOS/$(APP_NAME)" --dump

clean:
	rm -rf .build build
