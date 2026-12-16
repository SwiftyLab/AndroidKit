# Android build environment: the open-source Swift toolchain plus the matching Swift Android SDK.
# `make builder` downloads the SDK bundle on the host (verifying its checksum) into Docker/cache/, as
# containers behind a TLS-inspecting proxy can't reach swift.org. The NDK isn't baked in: the host's NDK
# is mounted read-only at /ndk and android-build.sh links its sysroot into the SDK on first use (only the
# sysroot and clang resource headers are used, so the macOS NDK works inside this Linux container).
ARG SWIFT_RELEASE=6.4.3
FROM swift:${SWIFT_RELEASE}-noble
ARG SWIFT_RELEASE
RUN apt-get update && apt-get install -y --no-install-recommends make zip unzip file && rm -rf /var/lib/apt/lists/*
COPY cache/swift-${SWIFT_RELEASE}-RELEASE_android.artifactbundle.tar.gz /tmp/android-sdk.tar.gz
RUN swift sdk install /tmp/android-sdk.tar.gz && rm /tmp/android-sdk.tar.gz
COPY android-build.sh /usr/local/bin/android-build
ENTRYPOINT ["/usr/local/bin/android-build"]
