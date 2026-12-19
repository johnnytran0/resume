#!/usr/bin/make
PDFLATEX_ENV = SOURCE_DATE_EPOCH=$$(git log -1 --no-patch --format=%ct)
SHELL= /bin/sh
SUPER_LINTER_IMAGE = $(shell sed -n 's/^FROM //p' Dockerfile.lint)
TEX_FILENAME = resume-johnny-tran
# Release to diff against; defaults to the newest non-draft release
BASE_TAG ?= $$(gh release list --exclude-drafts --limit 1 --json tagName --jq '.[0].tagName')

.PHONY: all brew clean clean-all diff docker docker-build docker-run lint

all: output/${TEX_FILENAME}.pdf

tex/glyphtounicode.tex:
	wget https://raw.githubusercontent.com/TeX-Live/texlive-source/svn70897/texk/lcdf-typetools/lcdf-typetools-src/glyphtounicode.tex \
		--directory-prefix=tex/

output/$(TEX_FILENAME).pdf: tex/glyphtounicode.tex tex/resume.tex
	${PDFLATEX_ENV} latexmk tex/resume.tex
	mv output/resume.pdf output/${TEX_FILENAME}.pdf

brew:
	brew install ghostscript imagemagick texlive

# Visual diff of the local build against a release, both built with the local
# toolchain so TeX version differences don't show up as changes (requires gh)
diff: output/${TEX_FILENAME}.pdf
	rm -rf output/base output/diff
	tag="${BASE_TAG}" && \
	git clone --quiet . output/base && \
	git -C output/base checkout --quiet "$$tag" && \
	cp tex/glyphtounicode.tex output/base/tex/ && \
	(cd output/base && ${PDFLATEX_ENV} latexmk -silent tex/resume.tex >/dev/null) && \
	BASE_LABEL="$$tag" HEAD_LABEL=local \
		scripts/visual-diff.sh output/base/output/resume.pdf output/${TEX_FILENAME}.pdf output/diff

clean:
	latexmk -C tex/resume.tex
	rm -f output/$(TEX_FILENAME).pdf

clean-all: clean
	rm -rf .cache .texlive output

docker: docker-build docker-run

docker-build:
	docker build --platform linux/amd64 --tag=pandoc/pdflatex .

docker-run:
	docker run -i --rm \
		--platform linux/amd64 \
		--network none \
		-u "$(shell id -u):$(shell id -g)" \
		-v ${PWD}:/data \
		-e HOME=/data \
		-e ${PDFLATEX_ENV} \
		pandoc/pdflatex tex/resume.tex

# https://github.com/super-linter/super-linter/issues/5070#issuecomment-1885881566
# https://github.com/super-linter/super-linter/issues/5070#issuecomment-2058901647
lint:
	docker run \
		--platform linux/amd64 \
		-e DEFAULT_BRANCH=main \
		-e IGNORE_GITIGNORED_FILES=true \
		-e MARKDOWN_CONFIG_FILE=.markdownlint.json \
		-e NATURAL_LANGUAGE_CONFIG_FILE=.textlintrc.json \
		-e RUN_LOCAL=true \
		-e SHELL=/bin/bash \
		-e VALIDATE_ALL_CODEBASE=true \
		-e VALIDATE_BIOME_FORMAT=false \
		-e VALIDATE_BIOME_LINT=false \
		-e VALIDATE_GIT_COMMITLINT=false \
		-e VALIDATE_MARKDOWN_PRETTIER=false \
		-e VALIDATE_PYTHON_RUFF=false \
		-e VALIDATE_PYTHON_RUFF_FORMAT=false \
		-e YAML_CONFIG_FILE=.yamllint.yml \
		-v ${PWD}:/tmp/lint \
		$(SUPER_LINTER_IMAGE)

output:
	mkdir -p output

output/${TEX_FILENAME}.md: output tex/glyphtounicode.tex
	pandoc -s --to=plain --wrap=none tex/resume.tex -o output/${TEX_FILENAME}.md

output/${TEX_FILENAME}.png: output output/${TEX_FILENAME}.pdf
	convert \
		-density 600 \
		-background white \
		-alpha background \
		-alpha off \
		-quality 100 \
		output/${TEX_FILENAME}.pdf output/${TEX_FILENAME}.png
