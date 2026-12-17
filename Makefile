VM ?= ansible-lab
VM_IP ?= 

ENV ?= dev
INVENTORY ?= inventory/$(ENV)
PLAYBOOK ?= playbooks/site.yml
VAULT_ID := $(ENV)@$(HOME)/.config/homelab/vault-$(ENV).pass
VAULT_FILE := $(INVENTORY)/group_vars/all/vault.yml

.PHONY: help deps lint apply check vault-edit test-idempotency test-firewall reset

# =============================================================================
# Help
# =============================================================================
help:
	@echo "Available targets:"
	@printf "%-22s %s\n" "help" "Show this help"
	@printf "%-22s %s\n" "deps" "Install dependencies"
	@printf "%-22s %s\n" "lint" "Run all linters"
	@printf "%-22s %s\n" "apply" "Apply Ansible playbook"
	@printf "%-22s %s\n" "check" "Run Ansible in check mode with diff"
	@printf "%-22s %s\n" "vault-edit" "Edit encrypted environment secrets"
	@printf "%-22s %s\n" "test-idempotency" "Test playbook idempotency"
	@printf "%-22s %s\n" "test-firewall" "Test vm firewall"
	@printf "%-22s %s\n" "reset" "Reset the $(VM)"

# =============================================================================
# Lint
# =============================================================================
deps:
	uv sync --locked
	uv run ansible-galaxy collection install -r collections/requirements.yml

lint:
	uv run yamllint .
	uv run ansible-lint
	uv run shellcheck tests/*.sh

# =============================================================================
# Ansible
# =============================================================================
vault-edit:
	uv run ansible-vault edit --vault-id $(VAULT_ID) $(VAULT_FILE)

apply:
	uv run ansible-playbook -i $(INVENTORY) $(PLAYBOOK) --vault-id $(VAULT_ID)

check:
	uv run ansible-playbook -i $(INVENTORY) $(PLAYBOOK) --check --diff --vault-id $(VAULT_ID)

test-idempotency:
	@echo "Testing Idempotency..."
	./tests/idempotency.sh $(PLAYBOOK) $(VAULT_ID)

test-firewall:
	@echo "Testing firewall..."
	./tests/firewall.sh $(or $(VM_IP),$(shell uv run ansible-inventory -i $(INVENTORY) --host $(VM) --vault-id $(VAULT_ID) | jq -r .ansible_host))

# =============================================================================
# VMs Operations
# =============================================================================
reset:
	@echo "Stopping VM..."
	vm stop $(VM)
	@echo ""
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
