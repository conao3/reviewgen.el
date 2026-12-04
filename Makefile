## Makefile

# Copyright (C) 2019  Naoya Yamashita

# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU Affero General Public License as
# published by the Free Software Foundation, either version 3 of the
# License, or (at your option) any later version.

# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
# See the GNU Affero General Public License for more details.

# You should have received a copy of the GNU Affero General Public License
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

all:

REPO_USER    := conao3
PACKAGE_NAME := reviewgen
REPO_NAME    := reviewgen.el

EMACS        ?= emacs
ELS          := $(PACKAGE_NAME).el

GIT_HOOKS    := pre-commit

##################################################

.PHONY: all git-hook help build lint test check clean

all: git-hook help

git-hook: $(GIT_HOOKS:%=.git/hooks/%)

.git/hooks/%: git-hooks/%
	cp -a $< $@

help:
	$(info )
	$(info Commands)
	$(info ========)
	$(info   - make          # Install git-hook to your local .git folder)
	$(info   - make build    # Compile Elisp files)
	$(info   - make test     # Compile Elisp files and test $(PACKAGE_NAME))
	$(info   - make check    # Run lint and tests)
	$(info )
	$(info Cleaning)
	$(info ========)
	$(info   - make clean    # Clean compiled files)
	$(info )
	$(info See https://github.com/$(REPO_USER)/$(REPO_NAME)#contributing)
	$(info )

##############################

%.elc: %.el
	$(EMACS) -Q --batch --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile $<

##############################

build: $(ELS:%.el=%.elc)

lint:
	$(EMACS) -Q --batch -l checkdoc --eval "(advice-add 'warn :override #'error)" --eval '(checkdoc-file "$(ELS)")'

test: build
	$(EMACS) -Q --batch -L . -l tests/reviewgen-tests.el -f ert-run-tests-batch-and-exit

check: lint test

clean:
	rm -f $(ELS:%.el=%.elc)
