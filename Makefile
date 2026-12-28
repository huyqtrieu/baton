BLOOD ?= blood
export BLOOD

.PHONY: core app install install-cli check test clean

core:
	mkdir -p bin
	cd core && $(BLOOD) build -o ../bin/baton

app: core
	sh scripts/build-app.sh

# Puts the app into /Applications and opens it. On its first start the app installs the baton command itself.
install: app
	-pkill -x Baton
	rm -rf /Applications/Baton.app
	ditto dist/Baton.app /Applications/Baton.app
	open /Applications/Baton.app

# Only the command, without the app.
install-cli: core
	sh scripts/install.sh

check:
	cd core && $(BLOOD) check
	-cd core && $(BLOOD) lint # known warnings are shown, not fatal

# The end-to-end script builds bin/baton, which the Swift tests then drive for real.
test:
	mkdir -p bin
	cd core && $(BLOOD) test
	sh core/tests/e2e/run.sh
	BATON_BINARY="$(CURDIR)/bin/baton" BATON_FAKE_TOOLS="$(CURDIR)/core/tests/e2e/fakes" swift test --package-path app

clean:
	rm -rf bin app/.build dist/Baton.app
