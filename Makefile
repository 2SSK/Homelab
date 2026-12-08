VM ?= ansible-lab

INVENTORY ?= inventory/dev
PLAYBOOK ?= playbooks/site.yml

.PHONY: help reset

# =============================================================================
# Help
# =============================================================================
help:
	@echo "Available targets:"
	@echo "  help   - Show this help"
	@echo "  reset  - Reset the $(VM)"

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

run:
	uv run ansible-playbook -i $(INVENTORY) $(PLAYBOOK)

