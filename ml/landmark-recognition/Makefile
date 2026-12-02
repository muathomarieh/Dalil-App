# Rebuild everything: `make` (dataset -> train -> evaluate -> Core ML -> report).
PY := .venv/bin/python

.PHONY: all venv dataset train evaluate export report clean

all: dataset train evaluate export report

venv: .venv/bin/python
.venv/bin/python:
	/opt/homebrew/bin/python3.12 -m venv .venv
	$(PY) -m pip install --upgrade pip
	$(PY) -m pip install -r requirements.txt

dataset: venv
	$(PY) scripts/build_dataset.py

train: venv
	cd scripts && ../$(PY) train.py

evaluate: venv
	cd scripts && ../$(PY) evaluate.py

export: venv
	cd scripts && ../$(PY) export_coreml.py

report: venv
	cd scripts && ../$(PY) write_report.py

clean:
	rm -rf checkpoints
