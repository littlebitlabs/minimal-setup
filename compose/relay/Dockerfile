# relay runtime image. The binary comes from fetch-binaries.sh (bin/linux-<arch>/relay).
# Nothing secret is baked in: the config and license are mounted, the keys come from the environment.
FROM debian:12-slim
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --no-create-home relay
COPY bin/linux-${TARGETARCH}/relay /usr/local/bin/relay
USER relay
ENTRYPOINT ["/usr/local/bin/relay", "-c", "/etc/minimal/relay.yml"]
