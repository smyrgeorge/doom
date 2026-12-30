# The tests on Linux, and the unit tests on a Mac with Docker
# (tests/linux/image.sh builds it; GitHub Actions too: docs/tests.md).
# Debian, set up as a user sets up theirs: Emacs by scripts/emacs.sh (GNU's
# release built from source, with xwidgets: WebKitGTK; XWIDGETS=no leaves them
# out, as most distributions do), then what init.el and the config need by
# scripts/tools.sh; and what the tests need on top.
# Doom isn't in it: the tests mount Doom's folder (synced for this Emacs).
#
# Built from the repository's root (`docker build -f tests/linux/Dockerfile
# .'): it copies the scripts and init.el (Dockerfile.dockerignore: nothing
# else). Each step's layer is cached until what it copies changes: Emacs's
# build, the longest, until scripts/emacs.sh (or os.sh, ui.sh) does.
FROM debian:trixie

ARG EMACS_VERSION=31.1
ARG XWIDGETS=yes
ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 LC_ALL=C.UTF-8 HOME=/root \
    PATH=/root/.local/bin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# What the scripts need first (README: git, curl; root needs no sudo).
RUN apt-get update && apt-get install -y --no-install-recommends git curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Emacs, as scripts/emacs.sh installs it (Doom left out: NO_DOOM).
COPY scripts/ui.sh scripts/os.sh scripts/emacs.sh /setup/scripts/
RUN EMACS_VERSION=$EMACS_VERSION XWIDGETS=$XWIDGETS NO_DOOM=1 /setup/scripts/emacs.sh \
    && rm -rf /var/lib/apt/lists/*

# What init.el and the config need, as scripts/tools.sh installs it.
COPY scripts/tools.sh /setup/scripts/
COPY init.el /setup/
RUN DOOM_INIT=/setup/init.el /setup/scripts/tools.sh && rm -rf /var/lib/apt/lists/*

# The tests' own: an X server and D-Bus for the GUI Emacs of the end-to-end
# tests, fonts for what the config's leave out, and Nerd Fonts' symbols (on
# Linux tools.sh leaves them to M-x nerd-icons-install-fonts; the merge's rows
# line up in the config's fonts). GitHub's release downloads fail now and then
# (an HTTP 618 once, the other image's same download fine): tried again, on
# any error (curl's --retry alone skips most HTTP errors), before failing.
RUN apt-get update && apt-get install -y --no-install-recommends \
      xvfb xauth dbus dbus-x11 procps unzip fonts-dejavu fonts-noto-color-emoji \
    && mkdir -p /usr/local/share/fonts/nerd \
    && curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors \
         https://github.com/ryanoasis/nerd-fonts/releases/latest/download/NerdFontsSymbolsOnly.zip -o /tmp/n.zip \
    && unzip -o /tmp/n.zip -d /usr/local/share/fonts/nerd && rm /tmp/n.zip && fc-cache -f \
    && rm -rf /var/lib/apt/lists/*

# What the tests need newer than Debian's, or that it hasn't: pandoc 3.8 or
# later (the preview's markup), and dolt (the leaks workflow's tests). Pinned,
# as scripts/tools.sh's releases are: the version and both sha256 upgraded
# together (GitHub shows each asset's).
ARG PANDOC=3.15 DOLT=2.9.1
RUN set -e; arch=$(dpkg --print-architecture); \
    case $arch in \
      amd64) pandoc=8cb01c687bb34322bbd52e8f159ef91132cba729030f047ffcb4a9cc8b2f35e4 \
             dolt=1fec77161092096c88d5e8cc3be777316041c1c45bd9f12df974829cdd64fe73 ;; \
      arm64) pandoc=78dd618967876d37e7afea776b0bf074a866751b28be55c44216c3fbae6f1794 \
             dolt=47e97a089555bc77241ebd03562b1617d529dc60d8b45dfe1f94fc69b0ec13ef ;; \
    esac; \
    get() { curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors "https://github.com/$1" -o "$2"; echo "$3  $2" | sha256sum -c -; }; \
    get "jgm/pandoc/releases/download/$PANDOC/pandoc-$PANDOC-1-$arch.deb" /tmp/pandoc.deb "$pandoc"; \
    get "dolthub/dolt/releases/download/v$DOLT/dolt-linux-$arch.tar.gz" /tmp/dolt.tgz "$dolt"; \
    dpkg -i /tmp/pandoc.deb; \
    tar -xzf /tmp/dolt.tgz -C /usr/local/bin --strip-components=2 "dolt-linux-$arch/bin/dolt"; \
    rm /tmp/pandoc.deb /tmp/dolt.tgz; pandoc --version | head -1; dolt version

# The Tree-sitter grammars, where every program finds its libraries: Emacs
# looks there last.
COPY tests/linux/grammars.el /setup/
RUN emacs --batch -Q -l /setup/grammars.el /usr/local/lib && ldconfig

WORKDIR /root/.config/doom
