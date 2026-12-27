#!/usr/bin/with-contenv bashio
set -e

declare certfile
declare ingress_interface
declare ingress_port
declare keyfile

ingress_port=""
ingress_interface=""
for _ in $(seq 1 30); do
    ingress_port=$(bashio::app.ingress_port) || ingress_port=""
    ingress_interface=$(bashio::app.ip_address) || ingress_interface=""
    if bashio::var.has_value "${ingress_port}" && bashio::var.has_value "${ingress_interface}"; then
        break
    fi
    sleep 1
done
if ! bashio::var.has_value "${ingress_port}" || ! bashio::var.has_value "${ingress_interface}"; then
    bashio::exit.nok "Supervisor did not report the ingress port and IP address"
fi

sed -i "s/%%port%%/${ingress_port}/g" /etc/nginx/servers/ingress.conf
sed -i "s/%%interface%%/${ingress_interface}/g" /etc/nginx/servers/ingress.conf

case "$(jq -r '.log_level // "info"' /data/options.json)" in
    warning) filter=' if=$log_4xx_5xx' ;;
    error) filter=' if=$log_5xx' ;;
    *) filter='' ;;
esac
echo "access_log /proc/1/fd/1 hassio${filter};" > /etc/nginx/includes/access_log.conf

rm -f /etc/nginx/servers/ssl.conf
if bashio::config.true 'ssl'; then
    certfile="/ssl/$(bashio::config 'certfile')"
    keyfile="/ssl/$(bashio::config 'keyfile')"

    if [ -f "${certfile}" ] && [ -f "${keyfile}" ]; then
        sed -e "s|%%certfile%%|${certfile}|g" -e "s|%%keyfile%%|${keyfile}|g" \
            /etc/nginx/templates/ssl.conf > /etc/nginx/servers/ssl.conf
        if [ ! -f /proc/net/if_inet6 ]; then
            sed -i '/listen \[::\]/d' /etc/nginx/servers/ssl.conf
        fi
        if nginx -t -q; then
            bashio::log.info "HTTPS enabled on port 8920"
        else
            rm -f /etc/nginx/servers/ssl.conf
            bashio::log.error "Invalid certificate or key. HTTPS is disabled"
        fi
    else
        bashio::log.error "SSL is enabled, but ${certfile} or ${keyfile} was not found. HTTPS is disabled"
    fi
fi
