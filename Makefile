VM ?= ansible-lab

INVENTORY ?= inventory/dev
PLAYBOOK ?= playbooks/site.yml

.PHONY: help deps lint apply check test-idempotency reset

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
	@printf "%-22s %s\n" "test-idempotency" "Test playbook idempotency"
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
	shellcheck tests/*.sh

# =============================================================================
# Ansible
# =============================================================================
apply:
	uv run ansible-playbook -i $(INVENTORY) $(PLAYBOOK)

check:
	uv run ansible-playbook -i $(INVENTORY) $(PLAYBOOK) --check --diff

test-idempotency:
	@echo "Testing Idempotency..."
	./tests/idempotency.sh $(PLAYBOOK)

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
