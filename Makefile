-include env_make

# Accept legacy build arguments during the image revision transition.
BASE_IMAGE_REVISION ?= $(if $(BASE_IMAGE_STABILITY_TAG),$(BASE_IMAGE_STABILITY_TAG),r4)

PHP_VER ?= 8.5

BASE_IMAGE_TAG = $(PHP_VER)
REGISTRY ?= docker.io
REPO ?= $(REGISTRY)/wodby/drupal-php
NAME = drupal-php-$(PHP_VER)

PLATFORM ?= linux/amd64

ifeq ($(TAG),)
    ifneq ($(PHP_DEV_MACOS),)
    	TAG = $(PHP_VER)-dev-macos
    else ifneq ($(PHP_DEV),)
        TAG = $(PHP_VER)-dev
    else
        TAG = $(PHP_VER)
    endif
endif

ifneq ($(PHP_DEV_MACOS),)
    NAME := $(NAME)-dev-macos
    BASE_IMAGE_TAG := $(BASE_IMAGE_TAG)-dev-macos
else ifneq ($(PHP_DEV),)
    NAME := $(NAME)-dev
    BASE_IMAGE_TAG := $(BASE_IMAGE_TAG)-dev
endif

ifneq ($(BASE_IMAGE_REVISION),)
    BASE_IMAGE_TAG := $(BASE_IMAGE_TAG)-$(BASE_IMAGE_REVISION)
endif

IMAGETOOLS_TAG ?= $(TAG)

ifneq ($(ARCH),)
	override TAG := $(TAG)-$(ARCH)
endif

.PHONY: build buildx-push buildx-build test push shell run start stop logs clean release

# Resolve the same pinned base image for every local and CI build target.
include base-images.mk

default: build

build:
	docker build --build-arg BASE_IMAGE="$(BASE_IMAGE)" -t $(REPO):$(TAG) ./

buildx-build:
	docker buildx build --build-arg BASE_IMAGE="$(BASE_IMAGE)" \
		--platform $(PLATFORM) \
		-t $(REPO):$(TAG) ./

buildx-push:
	docker buildx build --build-arg BASE_IMAGE="$(BASE_IMAGE)" --push \
		--platform $(PLATFORM) \
		-t $(REPO):$(TAG) ./

# CI combines the exact architecture images this workflow run pushed; see
# wodby/images arch-image-pins. Per-architecture tags are shared by every run,
# so an overlapping run may already have replaced one of them.
arch-image = $(if $(ARCH_IMAGE_PINS),$(or $(shell cat '$(ARCH_IMAGE_PINS)/$(subst :,_,$(subst /,_,$(1)))' 2>/dev/null),$(error No digest of $(1) was pushed by this workflow run)),$(1))

buildx-imagetools-create:
	docker buildx imagetools create -t $(REPO):$(IMAGETOOLS_TAG) \
				  $(call arch-image,$(REPO):$(TAG)-amd64) \
				  $(call arch-image,$(REPO):$(TAG)-arm64)
.PHONY: buildx-imagetools-create 

test:
	IMAGE=$(REPO):$(TAG) bash tests/workspace-contract.sh
	docker run --rm --network none --entrypoint /bin/bash -e DRUPAL_VERSION=11 -v "$(CURDIR)/tests/workspace-image-runtime.sh:/tmp/workspace-image-runtime.sh:ro" $(REPO):$(TAG) /tmp/workspace-image-runtime.sh
	bash tests/runtime-configuration.sh
	bash tests/workspace-checkout.sh
	docker run --rm --network none --entrypoint /docker-entrypoint.sh -e DRUPAL_VERSION=11 $(REPO):$(TAG) --configure-runtime
	docker run --rm --network none --user root \
		-v "$(CURDIR)/tests/asset-permissions.sh:/tmp/asset-permissions.sh:ro" \
		$(REPO):$(TAG) bash /tmp/asset-permissions.sh
	docker run --rm --network none --entrypoint /docker-entrypoint.sh -e DRUPAL_VERSION=12 $(REPO):$(TAG) --configure-runtime
ifeq ($(PHP_VER),8.2)
	@echo "Drupal 11 doesn't support PHP <8.3, Drupal 12 requires PHP 8.5"
	cd ./tests/10 && IMAGE=$(REPO):$(TAG) ./run.sh
else ifeq ($(PHP_VER),8.5)
	@echo "Drupal 10 doesn't support PHP 8.5"
	cd ./tests/11 && IMAGE=$(REPO):$(TAG) ./run.sh
	cd ./tests/12 && IMAGE=$(REPO):$(TAG) ./run.sh
else
	@echo "Drupal 12 requires PHP 8.5"
	cd ./tests/10 && IMAGE=$(REPO):$(TAG) ./run.sh
	cd ./tests/11 && IMAGE=$(REPO):$(TAG) ./run.sh
endif

push:
	docker push $(REPO):$(TAG)

shell:
	docker run --rm --name $(NAME) -i -t $(PORTS) $(VOLUMES) $(ENV) $(REPO):$(TAG) /bin/bash

run:
	docker run --rm --name $(NAME) $(PORTS) $(VOLUMES) $(ENV) $(REPO):$(TAG) $(CMD)

start:
	docker run -d --name $(NAME) $(PORTS) $(VOLUMES) $(ENV) $(REPO):$(TAG)

stop:
	docker stop $(NAME)

logs:
	docker logs $(NAME)

clean:
	-docker rm -f $(NAME)

release: build push

# Print the image make builds and pushes; CI pushes exactly this reference.
.PHONY: image-ref
image-ref:
	@printf '%s\n' '$(REPO):$(TAG)'
