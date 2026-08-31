###############################################################################
# See ./CONTRIBUTING.md
###############################################################################

.PHONY: build

ROOT_DIR:=$(shell dirname $(realpath $(firstword $(MAKEFILE_LIST))))
VERSION=$(shell grep __version__ httpie/__init__.py)
H1="\n\n\033[0;32m\#\#\# "
H1END=" \#\#\# \033[0m\n"


# We manage the environment with uv <https://docs.astral.sh/uv/>.
UV=uv
# Always sync both extras — `uv run --extra …` mutates the project env,
# so being explicit keeps dev tooling (flake8, twine, …) installed.
SYNC=$(UV) sync --extra dev --extra test
RUN=$(UV) run --extra dev --extra test

VENV_ROOT=.venv
VENV_BIN=$(VENV_ROOT)/bin


default: list-tasks


###############################################################################
# Default task to get a list of tasks when `make' is run without args.
# <https://stackoverflow.com/questions/4219255>
###############################################################################

list-tasks:
	@echo Available tasks:
	@echo ----------------
	@$(MAKE) -pRrq -f $(lastword $(MAKEFILE_LIST)) : 2>/dev/null | awk -v RS= -F: '/^# File/,/^# Finished Make data base/ {if ($$1 !~ "^[#.]") {print $$1}}' | sort | grep -E -v -e '^[^[:alnum:]]' -e '^$@$$'
	@echo


###############################################################################
# Installation
###############################################################################

all: uninstall-httpie install test


# Creates ./.venv (if needed) and installs HTTPie + all dev/test dependencies
# exactly as pinned in uv.lock.
install:
	@echo $(H1)Installing HTTPie and its dependencies$(H1END)
	$(SYNC)
	@echo
	@echo done.
	@echo
	@echo To activate the environment manually, run:
	@echo
	@echo "    source $(VENV_BIN)/activate"
	@echo
	@echo 'Or just prefix commands with `uv run`, e.g. `uv run http --version`.'
	@echo


# Install strictly from the lockfile and fail if it is out of date. Meant for CI.
install-locked:
	@echo $(H1)Installing from uv.lock$(H1END)
	$(SYNC) --locked
	@echo


# Re-resolve dependencies and update uv.lock.
lock:
	@echo $(H1)Updating uv.lock$(H1END)
	$(UV) lock
	@echo


clean:
	@echo $(H1)Cleaning up$(H1END)
	rm -rf $(VENV_ROOT)
	rm -rf *.egg dist build .coverage .cache .pytest_cache httpie.egg-info
	find . -name '__pycache__' -delete -o -name '*.pyc' -delete
	@echo


###############################################################################
# Testing
###############################################################################


test:
	@echo $(H1)Running tests$(HEADER_EXTRA)$(H1END)
	$(RUN) pytest $(COV)
	@echo


test-cover: COV=--cov=httpie --cov=tests
test-cover: HEADER_EXTRA=' (with coverage)'
test-cover: test


# test-all is meant to test everything — even this Makefile
test-all: clean install test test-dist codestyle
	@echo


test-dist: test-sdist test-bdist-wheel
	@echo


test-sdist: clean
	@echo $(H1)Testing sdist build an installation$(H1END)
	$(UV) build --sdist
	$(UV) run --isolated --no-project --with dist/*.tar.gz http --version
	@echo


test-bdist-wheel: clean
	@echo $(H1)Testing wheel build an installation$(H1END)
	$(UV) build --wheel
	$(UV) run --isolated --no-project --with dist/*.whl http --version
	@echo


twine-check:
	$(RUN) twine check dist/*


# Kept for convenience, "make codestyle" is preferred though
pycodestyle: codestyle


codestyle:
	@echo $(H1)Running flake8$(H1END)
	$(RUN) flake8 httpie/ tests/ extras/profiling/ docs/packaging/brew/
	@echo


codecov-upload:
	@echo $(H1)Running codecov$(H1END)
	$(UV) run --with codecov codecov
	@echo


doc-check:
	@echo $(H1)Running documentations checks$(H1END)
	mdl --git-recurse --style docs/markdownlint.rb .


###############################################################################
# Publishing to PyPi
###############################################################################


build:
	rm -rf build/ dist/
	mv httpie/internal/__build_channel__.py httpie/internal/__build_channel__.py.original
	echo 'BUILD_CHANNEL = "pip"' > httpie/internal/__build_channel__.py
	$(UV) build --sdist --wheel --out-dir dist/
	mv httpie/internal/__build_channel__.py.original httpie/internal/__build_channel__.py


publish: test-all publish-no-test


publish-no-test:
	@echo $(H1)Testing wheel build an installation$(H1END)
	@echo "$(VERSION)"
	@echo "$(VERSION)" | grep -q "dev" && echo '!!!Not publishing dev version!!!' && exit 1 || echo ok
	make build
	make twine-check
	$(RUN) twine upload --repository=httpie dist/*
	@echo



###############################################################################
# Uninstalling
###############################################################################

uninstall-httpie:
	@echo $(H1)Uninstalling httpie$(H1END)
	- $(UV) pip uninstall httpie >/dev/null 2>&1

	@echo "Verifying…"
	cd .. && ! $(ROOT_DIR)/$(VENV_BIN)/python -m httpie --version >/dev/null 2>&1

	@echo "Done"
	@echo


###############################################################################
# Homebrew
###############################################################################

brew-deps:
	$(RUN) python docs/packaging/brew/brew-deps.py

brew-test:
	@echo $(H1)Uninstalling httpie$(H1END)
	- brew uninstall httpie

	@echo $(H1)Building from source…$(H1END)
	- brew install --HEAD --build-from-source ./docs/packaging/brew/httpie.rb

	@echo $(H1)Verifying…$(H1END)
	http --version
	https --version

	@echo $(H1)Auditing…$(H1END)
	brew audit --strict httpie

###############################################################################
# Generated content
###############################################################################

content: man installation-docs

man: install
	@echo $(H1)Regenerate man pages$(H1END)
	$(RUN) python extras/scripts/generate_man_pages.py

installation-docs:
	@echo $(H1)Updating installation instructions in the docs$(H1END)
	$(RUN) python docs/installation/generate.py
