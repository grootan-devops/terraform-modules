.PHONY: contracts validate blueprints test verify catalog

# One or more module paths, for example MODULE=modules/aws/security/kms. Empty means every module.
MODULE ?=
JOBS ?= 4
# A part of the modules, for example PART=2/4, for a pipeline with several machines. Empty means all.
PART ?=
# Only what differs from this branch, and what uses it, for example CHANGED=origin/main. Empty means everything.
CHANGED ?=
VERIFY = python3 tests/verify_modules.py $(foreach path,$(MODULE),--module $(path)) $(if $(PART),--part $(PART)) $(if $(CHANGED),--changed $(CHANGED))

contracts:
	python3 -m unittest discover -s tests -p 'test_*.py' -v
	$(VERIFY) --static-only

validate:
	$(VERIFY) --jobs $(JOBS)

blueprints:
	python3 tests/verify_blueprints.py $(if $(CHANGED),--changed $(CHANGED))

# The blueprints use many modules, so a check of one module leaves them out.
test: validate $(if $(MODULE),,blueprints)

# After a change of "Connects to", "Values by environment", a variable or an output.
catalog:
	python3 tests/catalog.py --write

verify: contracts test
