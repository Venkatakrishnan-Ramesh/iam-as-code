MODULES := $(wildcard modules/aws/*) $(wildcard modules/gcp/*)
ROOTS   := $(MODULES) examples/aws examples/gcp

.PHONY: all fmt validate lint scan test policy docs docs-check ci
all: ci

fmt:
	terraform fmt -check -recursive -diff

validate:
	@set -e; for d in $(ROOTS); do \
	  echo "== validate $$d"; \
	  terraform -chdir=$$d init -backend=false -input=false >/dev/null; \
	  terraform -chdir=$$d validate; \
	done

lint:
	tflint --init
	@set -e; for d in $(ROOTS); do echo "== tflint $$d"; tflint --config=$(CURDIR)/.tflint.hcl --chdir=$$d; done

scan:
	checkov --config-file .checkov.yaml

test:
	@set -e; for d in $(MODULES); do \
	  echo "== terraform test $$d"; \
	  terraform -chdir=$$d init -backend=false -input=false >/dev/null; \
	  terraform -chdir=$$d test; \
	done

policy:
	python3 -m unittest discover -s policy/tests
	scripts/policy-gate.sh

docs:
	python3 docs/build.py

docs-check:
	python3 docs/build.py --check

ci: fmt validate lint scan test policy docs-check
