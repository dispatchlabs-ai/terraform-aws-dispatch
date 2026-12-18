TOFU ?= tofu
TERRAFORM ?= terraform

.PHONY: check check-tofu check-terraform validation-caller
check: check-tofu check-terraform check-cloud-web
	python3 scripts/test_publish_frontend.py

validation-caller:
	python3 scripts/validation-caller.py

check-tofu: validation-caller
	$(TOFU) fmt -check -recursive
	TF_DATA_DIR=.local/tofu $(TOFU) init -backend=false
	$(TOFU) -chdir=.local/validation init -backend=false
	$(TOFU) -chdir=.local/validation validate
	TF_DATA_DIR=.local/tofu $(TOFU) test

check-terraform: validation-caller
	$(TERRAFORM) fmt -check -recursive
	TF_DATA_DIR=.local/terraform $(TERRAFORM) init -backend=false
	$(TERRAFORM) -chdir=.local/validation init -backend=false
	$(TERRAFORM) -chdir=.local/validation validate
	# Terraform defers mock defaults until apply unless explicitly overridden.
	# OpenTofu supplies these defaults at plan and does not accept that option.
	python3 -c 'from pathlib import Path; p=Path(".local/terraform-tests"); p.mkdir(parents=True, exist_ok=True); [(p/f.name).write_text(f.read_text().replace("mock_provider \"aws\" {", "mock_provider \"aws\" {\n  override_during = plan")) for f in Path("tests").glob("*.tftest.hcl") ]'
	TF_DATA_DIR=.local/terraform $(TERRAFORM) test -test-directory=.local/terraform-tests

.PHONY: check-cloud-web
check-cloud-web:
	@set -eu; for cli in $(TOFU) $(TERRAFORM); do \
	  dir=$$(mktemp -d); trap 'rm -rf "$$dir"' EXIT; \
	  mkdir -p "$$dir/modules" "$$dir/examples"; \
	  cp -R modules/cloud-web "$$dir/modules/"; cp -R examples/cloud-web "$$dir/examples/"; \
	  "$$cli" -chdir="$$dir/examples/cloud-web" init -backend=false -input=false; \
	  "$$cli" -chdir="$$dir/examples/cloud-web" validate; \
	  "$$cli" -chdir="$$dir/modules/cloud-web" init -backend=false -input=false; \
	  "$$cli" -chdir="$$dir/modules/cloud-web" test; \
	  "$$cli" -chdir="$$dir/modules/cloud-web/access" init -backend=false -input=false; \
	  "$$cli" -chdir="$$dir/modules/cloud-web/access" test; \
	  rm -rf "$$dir"; trap - EXIT; \
	done
