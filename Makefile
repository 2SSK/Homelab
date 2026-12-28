VM ?= ansible-lab
VM_IP ?= 

ENV ?= dev
INVENTORY ?= inventory/$(ENV)
PLAYBOOK ?= playbooks/site.yml
VAULT_ID := $(ENV)@$(HOME)/.config/homelab/vault-$(ENV).pass
VAULT_FILE := $(INVENTORY)/group_vars/all/vault.yml

.PHONY: help deps lint apply patch check vault-edit test-idempotency test-firewall test-rules reset

help: ## Show this help
	@awk -F ':.*## ' '/^[a-zA-Z_-]+:.*## / { printf "  %-20s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

deps: ## Install dependencies
	uv sync --locked
	uv run ansible-galaxy collection install -r collections/requirements.yml

lint: ## Run all linters
	uv run yamllint .
	uv run ansible-lint
	uv run shellcheck tests/*.sh
	for f in roles/grafana/files/dashboards/*.json; do \
		uv run python -m json.tool "$$f" > /dev/null || { echo "Invalid JSON: $$f" >&2; exit 1; }; \
	done

apply: ## Apply Ansible playbook
	uv run ansible-playbook -i $(INVENTORY) $(PLAYBOOK) --vault-id $(VAULT_ID)

patch: ## Run rolling OS patching
	uv run ansible-playbook -i $(INVENTORY) playbooks/patch.yml --vault-id $(VAULT_ID)

check: ## Run Ansible in check mode with diff
	uv run ansible-playbook -i $(INVENTORY) $(PLAYBOOK) --check --diff --vault-id $(VAULT_ID)

vault-edit: ## Edit encrypted environment secrets
	uv run ansible-vault edit --vault-id $(VAULT_ID) $(VAULT_FILE)

test-rules: ## Validate and unit-test Prometheus rules
	./tests/rules.sh

test-idempotency: ## Test playbook idempotency
	./tests/idempotency.sh $(PLAYBOOK) $(VAULT_ID)

test-firewall: ## Test VM firewall
	@echo "Testing firewall..."
	./tests/firewall.sh $(or $(VM_IP),$(shell uv run ansible-inventory -i $(INVENTORY) --host $(VM) --vault-id $(VAULT_ID) | jq -r .ansible_host))

reset: ## Reset the $(VM)
	@echo "Stopping VM..."
	vm stop $(VM)
	@echo "Reverting snapshot..."
	vm revert $(VM) fresh
	@echo "Starting VM..."
	vm start $(VM)
	@echo ""
	@echo "Waiting for SSH (timeout: 60s)..."
	@timeout 60 sh -c 'until ssh -o ConnectTimeout=2 -o BatchMode=yes $(VM) true 2>/dev/null; do sleep 2; done' || { \
		echo "Error: SSH did not become available within 60 seconds."; \
		exit 1; \
	}
	@echo ""
	@echo "SSH is ready."
	@echo "Reset complete."
