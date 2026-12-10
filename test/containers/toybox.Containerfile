# A static toybox awk for the host platform (the `build` of [host-toybox] in test/containers.toml,
# which gives VERSION and SHA256). Toybox's awk is still in toys/pending, so it is not in the
# default build: `make awk` builds it alone, as a standalone binary. The binary is copied out of
# the image to test/bin/; statically linked, it runs on any Linux.

FROM alpine:3.22 AS build
ARG VERSION
ARG SHA256

RUN apk add --no-cache -q build-base linux-headers bash
ADD https://github.com/landley/toybox/archive/refs/tags/${VERSION}.tar.gz /tmp/src.tar.gz

WORKDIR /tmp/src

# -U_FORTIFY_SOURCE: Alpine's gcc enables it, and the fortify headers then wrap strncat, which
# toybox bans with a macro (the two collide at compile time)
RUN echo "${SHA256}  /tmp/src.tar.gz" | sha256sum -c && \
    tar -xzf /tmp/src.tar.gz --strip-components=1 && \
    CFLAGS=-U_FORTIFY_SOURCE LDFLAGS=--static scripts/single.sh awk

# only the binary, at /awk (test/platforms.py copies it to the awk of the platform)
FROM scratch
COPY --from=build /tmp/src/awk /awk
