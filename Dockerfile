# Kernelli OS — сборка в Docker (работает на Linux, macOS и Windows).
#
#   docker build -t kernelli-build .
#   docker run --rm -v "$PWD/out:/kernelli/out" kernelli-build
#   # ISO появится в ./out/icelive.iso
#
# На Windows (PowerShell):
#   docker run --rm -v "${PWD}\out:/kernelli/out" kernelli-build
#
FROM debian:trixie

RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential python3 python3-pil dpkg-dev curl ca-certificates \
      wget file xz-utils zstd cpio mtools qemu-system-x86 ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /kernelli
COPY . /kernelli

# deb-кеш и сборка — в /kernelli/build; результат копируем в /out
RUN mkdir -p /out && \
    make fetch && \
    KERNELLI_BUILD=/kernelli/build make && \
    cp -f /kernelli/build/icelive.iso /kernelli/build/icelive.iso.sha256 /out/ && \
    echo "ГОТОВО: /out/icelive.iso"

CMD ["bash", "-lc", "ls -la /out"]
