.PHONY: docs-install docs-serve docs-build docs-verify docs-clean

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

# docs-verify: builds the site strictly, then runs offline content checks
# against the built HTML and search index — covers the acceptance criteria
# listed in docs/index.md ("Open follow-ups" section).
docs-verify: docs-build
	@echo "→ checking each page renders an H1 …"
	@for slug in alert-automation-project alert-automation-pre-discovery alert-automation-hld; do \
	  if ! grep -q '<h1 ' "site/$$slug/index.html"; then \
	    echo "FAIL: no <h1> in site/$$slug/index.html"; exit 1; \
	  fi; \
	done
	@echo "→ checking '4,000 alerts' is searchable …"
	@grep -q "4,000 alerts" site/search/search_index.json || (echo "FAIL: '4,000 alerts' not in search index"; exit 1)
	@echo "→ checking ASCII diagram is preserved inside a fenced code block …"
	@grep -qE 'class="[^"]*highlight[^"]*"' site/alert-automation-hld/index.html || (echo "FAIL: HLD page has no highlighted code block"; exit 1)
	@grep -q 'ALERT SOURCES' site/alert-automation-hld/index.html || (echo "FAIL: ASCII diagram content not found in HLD page"; exit 1)
	@echo "→ checking viewport meta tag is set (mobile responsive) …"
	@grep -q 'name="viewport"' site/index.html || (echo "FAIL: viewport meta tag missing"; exit 1)
	@echo "→ checking dark/light palette toggle is wired …"
	@grep -q 'data-md-color-scheme' site/index.html || (echo "FAIL: palette scheme attribute missing"; exit 1)
	@echo "→ checking 404 page exists …"
	@test -s site/404.html || (echo "FAIL: site/404.html missing or empty"; exit 1)
	@echo "✔ all verification checks passed"

docs-clean:
	rm -rf site
