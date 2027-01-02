#!/usr/bin/env bash
# Entry point of the Gradle packaging container (Dockerfile.gradle). If SSL_CERT_FILE names a PEM bundle (a
# TLS-inspecting proxy's root, say), Java trusts its certificates too, as curl and git do: they're added to the
# system's Java trust store. Then it runs the command through android-build, which links the NDK into the Swift SDK.
set -euo pipefail
if [ -n "${SSL_CERT_FILE:-}" ] && [ -f "$SSL_CERT_FILE" ]; then
  mkdir -p /usr/local/share/ca-certificates/extra
  awk '/-----BEGIN CERTIFICATE-----/ { n++ } n { print > sprintf("/usr/local/share/ca-certificates/extra/cert-%03d.crt", n) }' \
    "$SSL_CERT_FILE"
  update-ca-certificates >/dev/null 2>&1
fi
exec /usr/local/bin/android-build "$@"
