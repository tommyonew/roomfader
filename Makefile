LOCK := lockf -k -t 7200 $(HOME)/Projects/.heavy-job.lock

.PHONY: help next test verify

help:
	@echo "make next     the slices that are ready to build"
	@echo "make test     package tests, no simulator"
	@echo "make verify   everything that exists so far"

next:
	@python3 scripts/next.py PLAN.md PROGRESS.md

test:
	@python3 scripts/test_next.py
	@$(LOCK) swift test

verify: test
