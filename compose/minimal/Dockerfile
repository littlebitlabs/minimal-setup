# minimal runtime image. The binary comes from fetch-binaries.sh (bin/linux-<arch>/minimal).
# Nothing secret is baked in: the config and license are mounted, the keys come from the environment.
FROM debian:12-slim
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --no-create-home minimal
COPY bin/linux-${TARGETARCH}/minimal /usr/local/bin/minimal
USER minimal
ENTRYPOINT ["/usr/local/bin/minimal", "-c", "/etc/minimal/minimal.yml"]
