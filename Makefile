# Carnet (fili-notes): build and run.
#
#   make                build the release binary
#   make test           unit tests
#   make check          formatting, then make test (what the CI runs)
#   make dev            fast build (target/fast); make run ARGS=FILE starts it with the QML read from the sources
PREFIX ?= /usr/local
CARGO ?= cargo
TARGET_DIR ?= $(if $(CARGO_TARGET_DIR),$(CARGO_TARGET_DIR),target)
QMAKE ?= $(firstword $(wildcard /usr/lib/qt6/bin/qmake6 /usr/lib64/qt6/bin/qmake6) $(shell command -v qmake6 qmake-qt6 2>/dev/null))
export QMAKE
FILI_UI ?= ../fili-ui

.PHONY: all build dev run test check test-editor

all: build

build:
	$(CARGO) build --release --locked

test:
	$(CARGO) test --release --locked

check:
	$(CARGO) fmt --check
	$(MAKE) test

dev:
	$(CARGO) build --profile fast

run:
	@test -x $(TARGET_DIR)/fast/fili-notes || { echo "build first (make dev)" >&2; exit 1; }
	FILI_QML_DIR=$(CURDIR)/qml $(TARGET_DIR)/fast/fili-notes $(ARGS)

# The block editor driven by a script, without a screen (tests/Main.qml), on a copy of a small note
test-editor: dev
	@mkdir -p $(TARGET_DIR)/test-editor && printf '# Title\n\nPara one\n\n- a\n- b\n\nend\n' > $(TARGET_DIR)/test-editor/t.md
	QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1 FILI_QML_DIR=$(CURDIR)/tests $(TARGET_DIR)/fast/fili-notes $(TARGET_DIR)/test-editor/t.md
