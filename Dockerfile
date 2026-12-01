# syntax=docker/dockerfile:1
FROM pandoc/latex:3.14@sha256:8077a199a829a05e19b61a0de7e447eb797e2edbec925412dfc9694d1aaeb4dd

RUN addgroup -g 10001 user; adduser -u 10000 --ingroup user --shell /bin/bash --home /home/user --disabled-password user

RUN tlmgr update --self && \
  tlmgr install \
    catchfile \
    collection-fontsextra \
    enumitem \
    lipsum \
    marvosym \
    moderncv \
    preprint \
    sourcecodepro \
    sourcesans \
    texlive-scripts \
    titlesec \
    xkeyval \
    xstring

USER 10000:10001

HEALTHCHECK CMD ["latexmk", "-v"]

ENTRYPOINT ["latexmk"]
