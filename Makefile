.PHONY: contracts validate test verify

# One or more module paths, for example MODULE=modules/aws/security/kms. Empty means every module.
MODULE ?=
JOBS ?= 4
VERIFY = python3 tests/verify_modules.py $(foreach path,$(MODULE),--module $(path))

contracts:
	python3 -m unittest discover -s tests -p 'test_*.py' -v
	$(VERIFY) --static-only

validate:
	$(VERIFY) --jobs $(JOBS)

test: validate

verify: contracts test
