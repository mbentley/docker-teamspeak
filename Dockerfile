# syntax=docker/dockerfile:1

# download and extract teamspeak in its own stage so only the server files are copied into the final image
FROM --platform=$BUILDPLATFORM mbentley/alpine:latest AS teamspeak

# optionally specify a version (e.g. --build-arg TS_SERVER_VER=3.13.7); also busts the cache when the upstream version changes
ARG TS_SERVER_VER

# download teamspeak (the specified version if TS_SERVER_VER is set, otherwise the latest); GNU wget since busybox's sends https requests through http_proxy. server.json only describes the latest release, so the URL and checksum come from it when building that release; an older TS_SERVER_VER reuses its URL pattern and falls back to the legacy .tar.bz2 naming (releases before 3.15.0). tar detects the compression itself
RUN apk add --no-cache jq wget
RUN <<'EOF'
set -e
wget -q -O /tmp/server.json https://www.teamspeak.com/versions/server.json
TS_LATEST_VER="$(jq -r '.linux.x86_64.version' /tmp/server.json)"
TS_LATEST_URL="$(jq -r '.linux.x86_64.mirrors["teamspeak.com"]' /tmp/server.json)"
TS_LATEST_CHECKSUM="$(jq -r '.linux.x86_64.checksum' /tmp/server.json)"
TS_SERVER_VER="${TS_SERVER_VER:-${TS_LATEST_VER}}"

if [ "${TS_SERVER_VER}" = "${TS_LATEST_VER}" ]
then
  wget -nv "${TS_LATEST_URL}" -O /tmp/teamspeak.tar
  echo "${TS_LATEST_CHECKSUM}  /tmp/teamspeak.tar" | sha256sum -c -
else
  echo "TS_SERVER_VER=${TS_SERVER_VER} is not the latest (${TS_LATEST_VER}); no checksum available to verify against"
  wget -nv "${TS_LATEST_URL//${TS_LATEST_VER}/${TS_SERVER_VER}}" -O /tmp/teamspeak.tar ||\
    wget -nv "https://files.teamspeak-services.com/releases/server/${TS_SERVER_VER}/teamspeak3-server_linux_amd64-${TS_SERVER_VER}.tar.bz2" -O /tmp/teamspeak.tar
fi

# extract into an empty directory since the top level directory name inside the tarball changed in 3.15.0
mkdir /tmp/teamspeak
tar xf /tmp/teamspeak.tar -C /tmp/teamspeak
mv /tmp/teamspeak/* /teamspeak
rm -rf /tmp/server.json /tmp/teamspeak.tar /tmp/teamspeak
EOF


# rebased/repackaged base image that only updates existing packages
FROM mbentley/debian:trixie
LABEL maintainer="Matt Bentley <mbentley@mbentley.net>"

ENV TS_DIRECTORY=/opt/teamspeak

ARG DEBIAN_FRONTEND=noninteractive

# install teamspeak runtime dependencies & generate the locale; python3-minimal runs ts3server_migrate.sh, which converts settings in the TeamSpeak 3.13 form on start. netcat-openbsd isn't used by the image; it's there for user-defined healthchecks (e.g. 'nc -z'), which worked on the Alpine variant through busybox
RUN apt-get update &&\
  apt-get install -y --no-install-recommends ca-certificates gosu locales netcat-openbsd python3-minimal tini &&\
  sed -i -e 's/# en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen &&\
  locale-gen &&\
  rm -rf /var/lib/apt/lists/*

# set the locale
ENV LANG=en_US.UTF-8 \
  LANGUAGE=en_US:en \
  LC_ALL=en_US.UTF-8

# standalone files; --link layers don't depend on the layers below them, so they stay cached (and the push can skip them) when the layers above change

# teamspeak server files
COPY --link --from=teamspeak /teamspeak /opt/teamspeak

# copy in entrypoint
COPY --link entrypoint.sh /entrypoint.sh

EXPOSE 9987/udp 10011 30033
ENTRYPOINT ["/entrypoint.sh"]
