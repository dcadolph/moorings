# Makefile gates the core package on line coverage: each target must stay at or above its floor.
# A floor is the first measured line coverage rounded down to 5. Later units raise it, never lower it.

SHELL := /bin/bash

# CORE_FLOOR is the floor for MooringsCore, measured 97.85 percent on 10-28.
CORE_FLOOR ?= 95
# ENGINE_FLOOR is the floor for MooringsEngine, measured 87.79 percent on 10-28.
ENGINE_FLOOR ?= 85

.PHONY: coverage

# coverage runs the tests with coverage on, prints the per-file table, and fails below a floor. It
# reads every test bundle the build made: one per package on older Swift, one per test target on
# newer Swift.
coverage:
	swift test --enable-code-coverage -Xswiftc -warnings-as-errors
	@bin="$$(swift build --show-bin-path)"; \
	profile="$$bin/codecov/default.profdata"; \
	test -f "$$profile" || { echo "coverage: missing $$profile" >&2; exit 1; }; \
	objects=(); \
	for b in "$$bin"/*.xctest; do \
		f="$$b/Contents/MacOS/$$(basename "$$b" .xctest)"; \
		test -f "$$f" || { echo "coverage: missing $$f" >&2; exit 1; }; \
		objects+=($${objects[0]:+-object} "$$f"); \
	done; \
	test $${#objects[@]} -gt 0 || { echo "coverage: no test bundle in $$bin" >&2; exit 1; }; \
	xcrun llvm-cov report "$${objects[@]}" -instr-profile="$$profile" Sources/MooringsCore Sources/MooringsEngine; \
	fail=0; \
	for pair in MooringsCore:$(CORE_FLOOR) MooringsEngine:$(ENGINE_FLOOR); do \
		target="$${pair%%:*}"; floor="$${pair##*:}"; \
		lines="$$(xcrun llvm-cov report "$${objects[@]}" -instr-profile="$$profile" "Sources/$$target" \
			| awk '$$1 == "TOTAL" { sub("%", "", $$10); print $$10 }')"; \
		echo "coverage: $$target lines $$lines percent, floor $$floor"; \
		awk -v l="$$lines" -v f="$$floor" 'BEGIN { exit !(l != "" && l + 0 >= f) }' || fail=1; \
	done; \
	exit $$fail
