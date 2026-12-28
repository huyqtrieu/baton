BLOOD ?= blood
export BLOOD

.PHONY: core app install check test clean

core:
	mkdir -p bin
	$(BLOOD) build -o bin/baton

app: core
	sh tools/build-app.sh

install: core
	sh tools/install.sh

check:
	$(BLOOD) check
	-$(BLOOD) lint # known warnings are shown, not fatal

# tests/e2e.sh builds bin/baton, which the Swift tests then drive for real.
test:
	$(BLOOD) test
	sh tests/e2e.sh
	BATON_BINARY="$(CURDIR)/bin/baton" BATON_FAKE_TOOLS="$(CURDIR)/tests/bin" swift test --package-path app

clean:
	rm -rf bin app/.build dist/Baton.app
