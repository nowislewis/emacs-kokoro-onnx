# emacs-kokoro-onnx — self-contained Kokoro TTS for Emacs
#
# This Makefile only downloads the model files. Python deps are up to you:
#
#   pip install -U kokoro-onnx soundfile     # in your venv of choice
#
# Quick start:
#   make            # download model files
#   make test       # speak a test sentence (needs deps + PYTHON set right)
#   make list-voices
#   make clean      # remove downloaded models

# Set this to the python that has kokoro-onnx + soundfile installed.
PYTHON      ?= python3

MODEL_DIR   := models
ONNX        := $(MODEL_DIR)/kokoro-v1.0.onnx
VOICES      := $(MODEL_DIR)/voices-v1.0.bin
BASE_URL    := https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0

DL          := $(shell command -v wget >/dev/null 2>&1 && echo "wget -q --show-progress -O" || echo "curl -L -o")

.PHONY: all models deps-hint test list-voices clean

all: models
	@echo
	@echo "Model files ready in $(MODEL_DIR)/"
	@$(MAKE) --no-print-directory deps-hint

deps-hint:
	@echo "Next: install Python deps in your venv if you haven't:"
	@echo "    pip install -U kokoro-onnx soundfile"
	@echo "Then:  make test   (set PYTHON=/path/to/venv/bin/python3 if needed)"

models: $(ONNX) $(VOICES)

$(ONNX):
	mkdir -p $(MODEL_DIR)
	$(DL) $(ONNX) $(BASE_URL)/kokoro-v1.0.onnx

$(VOICES):
	mkdir -p $(MODEL_DIR)
	$(DL) $(VOICES) $(BASE_URL)/voices-v1.0.bin

test: models
	@echo "Hello, this is Kokoro running on Guix from a local repo." | $(PYTHON) ./say-kokoro

list-voices: models
	@echo "" | $(PYTHON) ./say-kokoro --list-voices

clean:
	rm -rf $(MODEL_DIR)
