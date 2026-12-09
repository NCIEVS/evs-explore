# global service name
SERVICE                 := evsexplore

#######################################################################
#                 OVERRIDE THIS TO MATCH YOUR PROJECT                 #
#######################################################################
APP_VERSION             := $(shell echo `grep "^version =" web/build.gradle | sed 's/version = //'`)
VERSION                 := $(shell echo `grep "^version =" web/build.gradle | sed 's/version = //; s/.RELEASE//'`)

# Builds should be repeatable, therefore we need a method to reference the git
# sha where a version came from.
GIT_VERSION          	?= $(shell echo `git describe --match=NeVeRmAtCh --always --dirty`)
GIT_COMMIT          	?= $(shell echo `git log | grep -m1 -oE '[^ ]+$'`)
GIT_COMMITTED_AT        ?= $(shell echo `git log -1 --format=%ct`)
GIT_BRANCH				?=
FULL_VERSION            := v$(APP_VERSION)-g$(GIT_VERSION)
DOCKER_TAG              := $(shell grep "^version =" web/build.gradle | sed 's/version = //; s/"//g; s/.RELEASE//')
DOCKER_IMAGE            ?= $(SERVICE):$(DOCKER_TAG)

ifeq ($(OS),Windows_NT)
DOCKER                  ?= docker.exe
WEB_GRADLEW             := ./gradlew.bat
else
DOCKER                  ?= docker
WEB_GRADLEW             := ./gradlew
endif

.PHONY: build

# consider also "docker save..." and "docker load..." to avoid registry.
clean:
	cd web; $(WEB_GRADLEW) clean

# Build the library without tests.
build:
	cd web; $(WEB_GRADLEW) clean build -x test

# build the frontend
frontend:
	/bin/rm -rf web/src/main/resources/static/*
	cd frontend; ./gradlew build

test: 
	cd frontend; npm run test

# Run
run:
	cd frontend; npm start

# Build a Linux deployment image of the web module (uses the committed frontend in web/src/main/resources/static).
docker:
	@$(DOCKER) image inspect "$(DOCKER_IMAGE)" > /dev/null 2>&1 && $(DOCKER) rmi -f "$(DOCKER_IMAGE)" || true
	$(DOCKER) build --platform linux/amd64 --no-cache-filter=gradle-build --file web/Dockerfile --tag "$(DOCKER_IMAGE)" web

# Scan the image: prints HIGH and CRITICAL findings and writes the full HTML report to report-docker.html.
# Fails if HIGH or CRITICAL vulnerabilities are found (.trivyignore applies) or if the scan could not run.
scandocker:
	@/bin/rm -f report-docker.html; \
	trap '/bin/rm -f scan.tar' EXIT; \
	$(DOCKER) save -o scan.tar "$(DOCKER_IMAGE)" || { echo "FAILED: could not export $(DOCKER_IMAGE) - run make docker first"; exit 1; }; \
	trivy image --input scan.tar --scanners vuln --format template -o report-docker.html --template "@config/trivy/html.tpl" || { echo "FAILED: image scan could not run"; exit 1; }; \
	trivy image --input scan.tar --scanners vuln --severity HIGH,CRITICAL --exit-code 2 --format table; rc=$$?; \
	if [ $$rc -eq 2 ]; then echo "FAILED: HIGH or CRITICAL vulnerabilities found - see report-docker.html"; \
	elif [ $$rc -ne 0 ]; then echo "FAILED: image scan could not run"; \
	else echo "PASSED: no HIGH or CRITICAL vulnerabilities found"; fi; \
	exit $$rc

# Run against EVSRESTAPI exposed on the Docker host. EVSRESTAPI, Jena, and OpenSearch must be running.
rundocker:
	$(DOCKER) run --rm --name "$(SERVICE)" -p "4200:8080" \
		-e EVS_API_BASE_PATH="http://host.docker.internal:8082" \
		"$(DOCKER_IMAGE)"

releasetag:
	git tag -a "${VERSION}-RC-`/bin/date +%Y-%m-%d`" -m "Release ${VERSION}-RC-`/bin/date +%Y-%m-%d`"
	git push origin "${VERSION}-RC-`/bin/date +%Y-%m-%d`"

rmreleasetag:
	git tag -d "${VERSION}-RC-`/bin/date +%Y-%m-%d`"
	git push origin --delete "${VERSION}-RC-`/bin/date +%Y-%m-%d`"

tag: frontend
	@git diff --quiet HEAD -- || { echo "verify no repository changes on frontend build, commit changes from make frontend before running make tag"; exit 1; }
	git tag -a "v`/bin/date +%Y-%m-%d`-${APP_VERSION}" -m "Release `/bin/date +%Y-%m-%d`"
	git push origin "v`/bin/date +%Y-%m-%d`-${APP_VERSION}"

rmtag:
	git tag -d "v`/bin/date +%Y-%m-%d`-${APP_VERSION}"
	git push origin --delete "v`/bin/date +%Y-%m-%d`-${APP_VERSION}"

version:
	@echo $(APP_VERSION)

scan:
	trivy fs frontend/package-lock.json --format template -o report.html --template "@config/trivy/html.tpl"
	grep CRITICAL report.html
	cd web; ./gradlew dependencies --write-locks
	trivy fs web/gradle.lockfile --format template -o reportJava.html --template "@config/trivy/html.tpl"
	grep CRITICAL reportJava.html
	/bin/rm -rf web/gradle.lockfile
	

.PHONY: frontend
