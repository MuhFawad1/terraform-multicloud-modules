.DEFAULT_GOAL := help
DIRS := $(wildcard modules/*/ examples/*/)
MODULES := $(wildcard modules/*/)

help: ## Show targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-9s\033[0m %s\n", $$1, $$2}'

fmt: ## Format every file
	terraform fmt -recursive

validate: ## terraform validate every module and example against the real provider schemas
	@for d in $(DIRS); do echo "$$d"; terraform -chdir=$$d init -backend=false -input=false >/dev/null && terraform -chdir=$$d validate || exit 1; done

test: ## terraform test every module (mocked providers, no cloud credentials)
	@for d in $(MODULES); do echo "$$d"; terraform -chdir=$$d init -backend=false -input=false >/dev/null && terraform -chdir=$$d test || exit 1; done

lint: ## tflint with the AWS, azurerm and Google rulesets
	tflint --init && tflint --recursive --config "$(CURDIR)/.tflint.hcl"

scan: ## Trivy misconfiguration scan; fails on any finding
	trivy config --exit-code 1 .

all: validate test scan ## Everything CI runs except tflint

.PHONY: help fmt validate test lint scan all
