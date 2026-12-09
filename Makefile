VM ?= ansible-lab

INVENTORY ?= inventory/dev
PLAYBOOK ?= playbooks/site.yml

.PHONY: help lint apply check reset

# =============================================================================
# Help
# =============================================================================
help:
	@echo "Available targets:"
	@echo "  help   - Show this help"
	@echo "  lint   - Run all linters"
	@echo "  apply  - Apply Ansible Playbook"
	@echo "  check  - Run Ansible in check mode with diff"
	@echo "  reset  - Reset the $(VM)"

# =============================================================================
# Lint
# =============================================================================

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
