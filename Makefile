.PHONY: docs-install docs-serve docs-build docs-clean

VENV ?= .venv
PY   ?= $(VENV)/bin/python
PIP  ?= $(VENV)/bin/pip

$(VENV)/bin/activate:
	python3 -m venv $(VENV)
	$(PIP) install --upgrade pip
	$(PIP) install -r requirements.txt

docs-install: $(VENV)/bin/activate

docs-serve: docs-install
	$(VENV)/bin/mkdocs serve

docs-build: docs-install
	$(VENV)/bin/mkdocs build --strict

docs-clean:
	rm -rf site
