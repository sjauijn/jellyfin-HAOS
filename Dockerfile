ARG BUILD_FROM=lscr.io/linuxserver/jellyfin:12.4ubu2604-ls65
FROM ${BUILD_FROM}

ENV S6_CMD_WAIT_FOR_SERVICES=0 \
    S6_CMD_WAIT_FOR_SERVICES_MAXTIME=0 \
    S6_SERVICES_GRACETIME=0

ENV PUID=0 \
    PGID=0

RUN sed -i '/usermod\|groupmod/ s/$/ 2>\/dev\/null || true/' /etc/s6-overlay/s6-rc.d/init-adduser/run

COPY <<"EOF_INIT" /etc/s6-overlay/s6-rc.d/init-jellyfin-config/run
#!/usr/bin/with-contenv bashio

if bashio::config.has_value 'data_location'; then
    LOCATION="$(bashio::config 'data_location')"
else
    LOCATION=/data/jellyfin
fi
case "$LOCATION" in
    /share/* | /config/* | /data/* | /mnt/* | /media/*) ;;
    *)
        bashio::log.warning "data_location must be inside /share, /config, /data, /mnt or /media. Using /data/jellyfin"
        LOCATION=/data/jellyfin
        ;;
esac
printf '%s' "$LOCATION" > /var/run/s6/container_environment/LOCATION
bashio::log.info "Jellyfin data location: $LOCATION"

mkdir -p "$LOCATION"/{log,cache,data/plugins/configurations} /data/transcodes
if [ "$LOCATION" != /data/jellyfin ]; then
    mkdir -p "$LOCATION"/{tv,movies}
fi

if [ ! -L "$LOCATION/data/transcodes" ]; then
    rm -rf "$LOCATION/data/transcodes"
fi
ln -sfn /data/transcodes "$LOCATION/data/transcodes"

if [ ! -f "$LOCATION/network.xml" ] && [ -f /proc/net/if_inet6 ]; then
    cat > "$LOCATION/network.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<NetworkConfiguration xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
  <EnableIPv6>true</EnableIPv6>
  <LocalNetworkAddresses>
    <string>::</string>
  </LocalNetworkAddresses>
</NetworkConfiguration>
XML
fi
EOF_INIT

COPY <<"EOF_RUN" /etc/s6-overlay/s6-rc.d/svc-jellyfin/run
#!/usr/bin/with-contenv bash

if [[ -z "${FFMPEG_PATH}" ]] || [[ ! -f "${FFMPEG_PATH}" ]]; then
    FFMPEG_PATH=/usr/lib/jellyfin-ffmpeg/ffmpeg
fi

export \
    HOME="${LOCATION}" \
    JELLYFIN_DATA_DIR="${LOCATION}/data" \
    JELLYFIN_CONFIG_DIR="${LOCATION}" \
    JELLYFIN_LOG_DIR="${LOCATION}/log" \
    JELLYFIN_CACHE_DIR="${LOCATION}/cache" \
    JELLYFIN_WEB_DIR="/usr/share/jellyfin/web"

case "$(jq -r '.log_level // "info"' /data/options.json)" in
    debug) level=Debug ;;
    warning) level=Warning ;;
    error) level=Error ;;
    *) level="" ;;
esac
if [[ -n "$level" ]]; then
    export JELLYFIN_Serilog__MinimumLevel__Default="$level"
fi

/usr/local/bin/known-proxies.sh "$LOCATION" \
    || echo "WARNING: could not update KnownProxies in network.xml"

exec \
    s6-notifyoncheck -d -n 300 -w 1000 \
        s6-setuidgid abc /usr/bin/jellyfin \
        --ffmpeg="${FFMPEG_PATH}"
EOF_RUN

COPY rootfs/ /

COPY <<"EOF_STAGE2" /ha_stage2.sh
#!/usr/bin/with-contenv bash

for var in TZ DOCKER_MODS; do
    value="$(jq -r --arg k "$var" '.[$k] // empty' /data/options.json)"
    [ -n "$value" ] || continue
    printf '%s' "$value" > "/var/run/s6/container_environment/$var"
    export "$var=$value"
done

if [ -n "${TZ:-}" ] && [ -f "/usr/share/zoneinfo/$TZ" ]; then
    ln -snf "/usr/share/zoneinfo/$TZ" /etc/localtime
    echo "$TZ" > /etc/timezone
fi

exec /docker-mods
EOF_STAGE2

RUN chmod +x /ha_stage2.sh && find . -type f \( -name "*.sh" -o -name "run" -o -name "finish" \) -exec chmod +x {} \;

RUN mv /etc/nginx /tmp/nginx-addon && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates curl jq sed nginx xmlstarlet && \
    rm -rf /etc/nginx && mv /tmp/nginx-addon /etc/nginx && \
    mkdir -p /var/log/nginx && touch /var/log/nginx/error.log && \
    mkdir -p /tmp/bashio && \
    curl -fsSL https://github.com/hassio-addons/bashio/archive/v0.19.0.tar.gz | tar -xz --strip 1 -C /tmp/bashio && \
    rm -rf /usr/lib/bashio && mv /tmp/bashio/lib /usr/lib/bashio && \
    ln -sf /usr/lib/bashio/bashio /usr/bin/bashio && \
    rm -rf /tmp/bashio && apt-get clean && rm -rf /var/lib/apt/lists/*

ENV S6_STAGE2_HOOK=/ha_stage2.sh

ARG BUILD_ARCH
ARG BUILD_VERSION
ENV BUILD_VERSION="${BUILD_VERSION}"
LABEL \
    io.hass.version="${BUILD_VERSION}" \
    io.hass.arch="${BUILD_ARCH}" \
    io.hass.type="app" \
    maintainer="sjauijn"

HEALTHCHECK \
    --interval=30s \
    --retries=5 \
    --start-period=30s \
    --timeout=25s \
    CMD curl -A "HealthCheck: Docker/1.0" -s -f "http://127.0.0.1:8096/health" >/dev/null 2>&1 || exit 1
