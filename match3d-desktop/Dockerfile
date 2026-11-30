# syntax=docker/dockerfile:1
#
# Selkies-Webdesktop (linuxserver/webtop) für ARM64 (z. B. OCI Ampere A1)
# mit Box64 + Wine (x86_64, WoW64) + Mesa-Softwarerendering.
# Ziel: Windows-x64-Spiele mit DirectX ohne GPU laufen lassen (langsam).

ARG BASE_IMAGE=lscr.io/linuxserver/webtop:ubuntu-xfce

# --- Stufe 1: Box64 aus dem Quellcode bauen (nativ ARM64) -------------------
FROM ubuntu:24.04 AS box64-build
ARG BOX64_VERSION=v0.4.4
RUN apt-get update \
 && apt-get install -y --no-install-recommends git ca-certificates cmake make gcc g++ python3 \
 && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch "${BOX64_VERSION}" https://github.com/ptitSeb/box64 /src/box64 \
 && cmake -S /src/box64 -B /src/box64/build -DARM_DYNAREC=ON -DCMAKE_BUILD_TYPE=RelWithDebInfo \
 && cmake --build /src/box64/build -j"$(nproc)" \
 && install -Dm755 /src/box64/build/box64 /out/usr/local/bin/box64 \
 && mkdir -p /out/usr/lib/box64-x86_64-linux-gnu \
 && cp -a /src/box64/x64lib/. /out/usr/lib/box64-x86_64-linux-gnu/ \
 && if [ -f /src/box64/system/box64.box64rc ]; then \
      install -Dm644 /src/box64/system/box64.box64rc /out/etc/box64.box64rc; fi

# --- Stufe 2: Desktop-Image ---------------------------------------------------
FROM ${BASE_IMAGE}
ARG WINE_VERSION=11.0
# ncrypt.dll aus dieser Version übernehmen (Fix für NCryptImportKey mit Parametern;
# Wine 11.0 liefert dort NTE_NOT_SUPPORTED 0x80090029). Leer = nicht ersetzen.
ARG NCRYPT_WINE_VERSION=11.22
ARG DXVK_VERSION=2.7.1

# Laufzeit-Bibliotheken (ARM64-nativ; Box64 "wrapped" sie für Wine).
# Paketnamen mit Alternativen, weil Ubuntu 24.04 einige auf *t64 umbenannt hat.
RUN apt-get update \
 && for spec in ca-certificates curl xz-utils cabextract \
      mesa-utils mesa-vulkan-drivers libgl1-mesa-dri libegl1 libvulkan1 vulkan-tools \
      libfreetype6 libfontconfig1 "libgnutls30t64|libgnutls30" "libasound2t64|libasound2" \
      libpulse0 libsdl2-2.0-0 libdbus-1-3 libudev1 xfce4-terminal; do \
      ok=""; \
      for p in $(echo "$spec" | tr '|' ' '); do \
        if apt-get install -y --no-install-recommends "$p"; then ok=1; break; fi; \
      done; \
      [ -n "$ok" ] || { echo "Paket nicht installierbar: $spec" >&2; exit 1; }; \
    done \
 && rm -rf /var/lib/apt/lists/*

# Wine (x86_64, WoW64-Build: 32-Bit-Programme laufen ohne Box86)
RUN curl -fsSL -o /tmp/wine.tar.xz \
      "https://github.com/Kron4ek/Wine-Builds/releases/download/${WINE_VERSION}/wine-${WINE_VERSION}-amd64-wow64.tar.xz" \
 && mkdir -p /opt/wine \
 && tar -xJf /tmp/wine.tar.xz -C /opt/wine --strip-components=1 \
 && rm /tmp/wine.tar.xz \
 && if [ -n "${NCRYPT_WINE_VERSION}" ]; then \
      curl -fsSL -o /tmp/wine-n.tar.xz \
        "https://github.com/Kron4ek/Wine-Builds/releases/download/${NCRYPT_WINE_VERSION}/wine-${NCRYPT_WINE_VERSION}-amd64-wow64.tar.xz" \
      && mkdir -p /tmp/wn \
      && tar -xJf /tmp/wine-n.tar.xz -C /tmp/wn --strip-components=1 --wildcards '*/lib/wine/x86_64-windows/ncrypt.dll' \
      && cp /tmp/wn/lib/wine/x86_64-windows/ncrypt.dll /opt/wine/lib/wine/x86_64-windows/ncrypt.dll \
      && rm -rf /tmp/wn /tmp/wine-n.tar.xz; \
    fi

# DXVK (optional, DirectX 9-11 -> Vulkan/lavapipe; Aktivierung per dxvk-install)
RUN curl -fsSL -o /tmp/dxvk.tar.gz \
      "https://github.com/doitsujin/dxvk/releases/download/v${DXVK_VERSION}/dxvk-${DXVK_VERSION}.tar.gz" \
 && mkdir -p /opt/dxvk \
 && tar -xzf /tmp/dxvk.tar.gz -C /opt/dxvk --strip-components=1 \
 && rm /tmp/dxvk.tar.gz

COPY --from=box64-build /out/ /
COPY rootfs/ /

# Wrapper: "wine" / "wineserver" laufen über Box64
RUN for b in wine wineserver; do \
      printf '#!/bin/sh\nexec box64 /opt/wine/bin/%s "$@"\n' "$b" > "/usr/local/bin/$b"; \
    done \
 && ln -sf /usr/local/bin/wine /usr/local/bin/wine64 \
 && chmod 755 /usr/local/bin/* \
 && if [ -x /usr/bin/bwrap ]; then \
      dpkg-divert --local --rename --divert /usr/bin/bwrap.real --add /usr/bin/bwrap \
      && install -m 755 /usr/local/lib/match3d/bwrap-fallback /usr/bin/bwrap; \
    fi

ENV WINEPREFIX=/config/.wine \
    WINEDEBUG=-all \
    WINESERVER=/opt/wine/bin/wineserver \
    BOX64_LD_LIBRARY_PATH=/usr/lib/box64-x86_64-linux-gnu \
    LIBGL_ALWAYS_SOFTWARE=1 \
    GALLIUM_DRIVER=llvmpipe
