# Image d'essai : de quoi construire le paquet, l'installer et piloter l'app sans écran.
#   docker build --build-arg BASE=debian:13 -t lumio-essai-debian13 linux/tools
ARG BASE=ubuntu:24.04
FROM ${BASE}
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends \
    dpkg-dev fakeroot lintian ca-certificates \
    xvfb xauth dbus-x11 libgl1-mesa-dri libegl1 libgles2 imagemagick xdotool fonts-dejavu-core \
    && rm -rf /var/lib/apt/lists/*
