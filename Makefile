# Carnet (fili-notes): build, run and install.
#
#   sudo make install   install under /usr/local (PREFIX=/usr for a system package)
#   make install-data PREFIX=~/.local   everything but the binary
#   make                build the release binary
#   make test           unit tests
#   make check          formatting, then make test (what the CI runs)
#   make dev            fast build (target/fast); make run ARGS=FILE starts it with the QML read from the sources
PREFIX ?= /usr/local
DESTDIR ?=
BINDIR ?= $(PREFIX)/bin
DATADIR ?= $(PREFIX)/share
CARGO ?= cargo
TARGET_DIR ?= $(if $(CARGO_TARGET_DIR),$(CARGO_TARGET_DIR),target)
QMAKE ?= $(firstword $(wildcard /usr/lib/qt6/bin/qmake6 /usr/lib64/qt6/bin/qmake6) $(shell command -v qmake6 qmake-qt6 2>/dev/null))
export QMAKE
FILI_UI ?= ../fili-ui

.PHONY: all build dev run test check install install-data uninstall test-editor test-window

all: build

build:
	$(CARGO) build --release --locked

test:
	$(CARGO) test --release --locked
	python3 -I scripts/check-i18n.py
	python3 -I scripts/check-shell-menu.py
	python3 -I scripts/fili-api-lint --app .

check:
	$(CARGO) fmt --check
	$(CARGO) clippy --release --locked --all-targets -- -D warnings
	$(MAKE) test

install: build install-data
	install -Dm755 $(TARGET_DIR)/release/fili-notes $(DESTDIR)$(BINDIR)/fili-notes
	ln -sf fili-notes $(DESTDIR)$(BINDIR)/carnet

install-data:
	install -Dm644 data/fili-notes.desktop $(DESTDIR)$(DATADIR)/applications/fili-notes.desktop
	install -Dm644 data/fili-notes-tasks.desktop $(DESTDIR)$(DATADIR)/applications/fili-notes-tasks.desktop
	install -Dm644 icons/fili-notes.svg $(DESTDIR)$(DATADIR)/icons/hicolor/scalable/apps/fili-notes.svg
	install -Dm644 icons/fili-notes-tasks.svg $(DESTDIR)$(DATADIR)/icons/hicolor/scalable/apps/fili-notes-tasks.svg
	install -Dm644 LICENSE $(DESTDIR)$(DATADIR)/licenses/fili-notes/LICENSE
	for f in licenses/*; do install -Dm644 $$f $(DESTDIR)$(DATADIR)/licenses/fili-notes/$$(basename $$f); done
	mkdir -p $(DESTDIR)$(DATADIR)/filigrane/shell
	cp -r shell/. $(DESTDIR)$(DATADIR)/filigrane/shell/

uninstall:
	rm -f $(DESTDIR)$(BINDIR)/fili-notes $(DESTDIR)$(BINDIR)/carnet
	rm -f $(DESTDIR)$(DATADIR)/applications/fili-notes.desktop $(DESTDIR)$(DATADIR)/applications/fili-notes-tasks.desktop
	rm -f $(DESTDIR)$(DATADIR)/icons/hicolor/scalable/apps/fili-notes.svg $(DESTDIR)$(DATADIR)/icons/hicolor/scalable/apps/fili-notes-tasks.svg
	rm -rf $(DESTDIR)$(DATADIR)/licenses/fili-notes
	rm -f $(DESTDIR)$(DATADIR)/filigrane/shell/ctl/fili-notes.json $(DESTDIR)$(DATADIR)/filigrane/shell/appmenu/fili-notes.json $(DESTDIR)$(DATADIR)/filigrane/shell/lia/fili-notes.md $(DESTDIR)$(DATADIR)/filigrane/shell/firewall/fili-notes.toml

dev:
	$(CARGO) build --profile fast

run:
	@test -x $(TARGET_DIR)/fast/fili-notes || { echo "build first (make dev)" >&2; exit 1; }
	FILI_QML_DIR=$(CURDIR)/qml $(TARGET_DIR)/fast/fili-notes $(ARGS)

# The block editor driven by a script, without a screen (tests/Main.qml), on a copy of a small note. Its own runtime,
# state, config and vault: an open window of Carnet is neither reached nor touched.
T = $(abspath $(TARGET_DIR))/test-editor
test-editor: dev
	@mkdir -p $(T)/run $(T)/state $(T)/config $(T)/vault && chmod 700 $(T)/run
	@printf '# Title\n\nPara one\n\n- a\n- b\n\nend\n' > $(T)/vault/t.md
	@# A clipboard of its own: the one of the session is never read nor written
	@mkdir -p $(T)/bin && printf '#!/bin/sh\ncat > %s\n' '$(T)/clipboard' > $(T)/bin/wl-copy && \
		printf '#!/bin/sh\ncat %s\n' '$(T)/clipboard' > $(T)/bin/wl-paste && chmod +x $(T)/bin/wl-copy $(T)/bin/wl-paste
	PATH=$(T)/bin:$$PATH XDG_RUNTIME_DIR=$(T)/run XDG_STATE_HOME=$(T)/state XDG_CONFIG_HOME=$(T)/config FILI_NOTES_VAULT=$(T)/vault \
	QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1 FILI_QML_DIR=$(CURDIR)/tests $(TARGET_DIR)/fast/fili-notes $(T)/vault/t.md

# The window driven by a script (tests/window/Main.qml), on a vault of one note. A new folder under TARGET_DIR each run
# (`gio trash` refuses a tmpfs); they are small and stay until the build folder is cleaned.
test-window: dev
	@d=$$(mktemp -d $(abspath $(TARGET_DIR))/test-window.XXXXXX) && mkdir -p $$d/run $$d/state $$d/config $$d/data $$d/vault && \
	chmod 700 $$d/run && printf 'see [[Later]]\n' > $$d/vault/a.md && \
	mkdir -p $$d/bin $$d/outside && for n in cal im xdg-open video wl-copy wl-paste; do ln -s $(CURDIR)/tests/window/stub.py $$d/bin/$$n; done && \
	printf 'see\n' > $$d/outside/budget.ods && printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 120]>>endobj\ntrailer<</Root 1 0 R>>\n' > $$d/outside/plan.pdf && \
	mpv --no-config --really-quiet 'av://lavfi:testsrc=duration=20:size=320x240:rate=10' --of=mp4 --o=$$d/outside/clip.mp4 && \
	printf '<svg xmlns="http://www.w3.org/2000/svg" width="240" height="120"><rect width="240" height="120" fill="#4a7"/></svg>\n' > $$d/outside/green.svg && \
	PATH=$$d/bin:$$PATH STUB_DIR=$$d FILI_NOTES_CONTACT=$(CURDIR)/tests/window/contact.py FILI_NOTES_CAL=$$d/bin/cal FILI_NOTES_IM=$$d/bin/im FILI_NOTES_OPEN=$$d/bin/xdg-open FILI_NOTES_VIDEO=$$d/bin/video FILI_NOTES_AO=null XDG_CACHE_HOME=$$d/cache \
	XDG_RUNTIME_DIR=$$d/run XDG_STATE_HOME=$$d/state XDG_CONFIG_HOME=$$d/config XDG_DATA_HOME=$$d/data FILI_NOTES_VAULT=$$d/vault \
	QT_QPA_PLATFORM=offscreen FILI_QML_DIR=$(CURDIR)/tests/window $(TARGET_DIR)/fast/fili-notes
