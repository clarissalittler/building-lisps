.PHONY: test book

test:
	sbcl --script tests/check.lisp
	sbcl --script tests/target.lisp
	@set -e; d=$$(mktemp -d); trap 'rm -f "$$d/ring"; rmdir "$$d"' EXIT; \
	 sbcl --script tools/image.lisp save "$$d/ring"; \
	 sbcl --script tools/image.lisp restore "$$d/ring"
	sbcl --script tests/bootstrap-tests.lisp

book:
	python3 tools/book.py
