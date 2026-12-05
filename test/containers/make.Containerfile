# GNU Make, patched to print how it reads each line, in the format of test/parser.spec (see
# test/test_make_spec.py and test/test_make_fixtures.py). test/containers/Makefile builds it,
# with VERSION and SHA256, and copies the binary to test/bin/make-trace; statically linked, it
# runs on any Linux.

FROM alpine:3.22 AS build
ARG VERSION
ARG SHA256

RUN apk add --no-cache -q build-base
ADD https://ftp.gnu.org/gnu/make/make-${VERSION}.tar.gz /tmp/src.tar.gz
COPY make-${VERSION}-trace.patch /tmp/trace.patch

WORKDIR /tmp/src
RUN echo "${SHA256}  /tmp/src.tar.gz" | sha256sum -c && \
    tar -xzf /tmp/src.tar.gz --strip-components=1 && patch -p1 < /tmp/trace.patch && \
    ./configure --disable-nls LDFLAGS=-static && make

# only the binary
FROM scratch
COPY --from=build /tmp/src/make /make-trace
