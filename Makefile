.DEFAULT_GOAL := help

.PHONY: help

help:
	@grep -E '(^[a-zA-Z0-9_-]+:.*?##.*$$)|(^##)' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[32m%-30s\033[0m %s\n", $$1, $$2}' | sed -e 's/\[32m##/[33m/'

install: install-skills
	ln -sf  "$(shell pwd)/functions" ~/.bash
	ln -sf  "$(shell pwd)/git/hooks" ~/.git

install-skills:
	mkdir -p ~/.claude/skills
	for skill in "$(CURDIR)"/skills/*/; do ln -sfn "$${skill%/}" ~/.claude/skills/"$$(basename "$$skill")"; done
