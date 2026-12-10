# Build test/bin/make-trace: GNU Make, patched to print how it reads each line (see
# make.Containerfile). test/test_make_spec.py and test/test_make_fixtures.py are skipped without it.
#
#   make -C test/containers make-trace [ENGINE=docker]

ENGINE := podman
VERSION := 4.4.1
SHA256 := dd16fb1d67bfab79a72f5e8390735c49e3e8e70b4945a15ab1f81ddb78658fb3
BIN_DIR := ../bin
# where the engine writes the last stage of the image
BUILD_DIR := make-trace-build

## Show this help
.PHONY: help
help:
	@awk -v SUBST='$$(BIN_DIR):$(BIN_DIR)' -f ../../makefile-doc.awk $(MAKEFILE_LIST)

## Build $(BIN_DIR)/make-trace (test/test_make_spec.py and test/test_make_fixtures.py use it)
.PHONY: make-trace
make-trace: | $(BIN_DIR)
	rm -rf $(BUILD_DIR)
	$(ENGINE) build \
		--file make.Containerfile \
		--build-arg VERSION=$(VERSION) \
		--build-arg SHA256=$(SHA256) \
		--output type=local,dest=$(BUILD_DIR) .
	mv $(BUILD_DIR)/make-trace $(BIN_DIR)/make-trace
	cp make-$(VERSION)-trace.patch $(BIN_DIR)/.make-trace.patch
	rm -rf $(BUILD_DIR)

$(BIN_DIR):
	mkdir -p $@

clean-make-trace:  ## Delete make-trace binary
	@rm -f $(BIN_DIR)/make-trace $(BIN_DIR)/.make-trace.patch
