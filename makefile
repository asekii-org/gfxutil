CRYSTAL ?= crystal
THREADS ?= 2

.PHONY: all help spec gl

all: help

help:               ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36mmake %-18s\033[0m \033[2;37m%s\033[0m\n", $$1, $$2}'

spec:               ## Run spec suite
	$(CRYSTAL) spec --threads $(THREADS)

gl:                 ## Regenerate src/gfxutil/gl/api.cr from tools/gl.xml.gz
	$(CRYSTAL) run tools/gen_gl.cr
