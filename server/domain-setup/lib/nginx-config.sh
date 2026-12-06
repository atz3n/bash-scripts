#!/bin/bash

set -euo pipefail

###################################################################################################
# DEFAULT CONFIGURATION
###################################################################################################

DOMAIN="<new domain>"
PORT="<new internal port mapping>"
ALLOW_WEBSOCKET=false


###################################################################################################
# PARAMETER PARSING
###################################################################################################

while getopts "h?w?p:d:" opt; do
    case "$opt" in
    h)
        echo "Parameter:"
        echo "-d  <new domain>"
        echo "-p  <new internal port mapping>"
        echo "-w  (allow websocket connection)"
        exit 0
        ;;
    d)
        DOMAIN=$OPTARG
        ;;
    p)
        PORT=$OPTARG
        ;;
    w)
        ALLOW_WEBSOCKET=true
        ;;
    esac
done

if [ "${DOMAIN}" = "<new domain>" ] || [ "${PORT}" = "<new internal port mapping>" ]; then
    echo "ERROR: domain and port must be set (via -d, -p or in the script configuration)."
    exit 1
fi


###################################################################################################
# DEFINES
###################################################################################################

NGINX_CONF="/etc/nginx/conf.d/${DOMAIN}.http.conf"

NGINX_LETS_ENCRYPT_GATEWAY_CONFIG="
server {
    server_name ${DOMAIN};
    listen 80;

    location / {
        proxy_bind 127.0.0.1;
        proxy_set_header Host \$host;
        proxy_pass http://127.0.0.1:${PORT};
    }
}
"


NGINX_LETS_ENCRYPT_GATEWAY_WITH_WEBSOCKET_CONFIG="
server {
    server_name ${DOMAIN};
    listen 80;

    location / {
        proxy_bind 127.0.0.1;
        proxy_pass http://127.0.0.1:${PORT};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \"Upgrade\";
        proxy_set_header Host \$host;
        proxy_read_timeout 86400s;
        proxy_send_timeout 86400s;
    }
}
"


###################################################################################################
# MAIN
###################################################################################################

echo "[INFO] creating gateway..."
sudo mkdir -p /etc/nginx/conf.d

if [ ${ALLOW_WEBSOCKET} == true ]; then
    echo "${NGINX_LETS_ENCRYPT_GATEWAY_WITH_WEBSOCKET_CONFIG}" | sudo tee "${NGINX_CONF}" > /dev/null
else
    echo "${NGINX_LETS_ENCRYPT_GATEWAY_CONFIG}" | sudo tee "${NGINX_CONF}" > /dev/null
fi

# validate before applying, so a broken config never takes nginx down
sudo nginx -t
if sudo systemctl is-active --quiet nginx; then
    sudo systemctl reload nginx
else
    sudo systemctl start nginx
fi

echo "" && echo "[INFO] requesting Let's Encrypt certificate(s)..."
if sudo certbot certificates 2>/dev/null | grep -q "Certificate Name: ${DOMAIN}$"; then
    # A certificate already exists: redeploy it into the (freshly rewritten)
    # config instead of hitting the ACME API again — no issuance, no rate limit.
    echo "[INFO] certificate for ${DOMAIN} already exists, redeploying it..."
    sudo certbot install --cert-name "${DOMAIN}" --nginx
else
    sudo certbot --nginx --agree-tos --register-unsafely-without-email --rsa-key-size 4096 --redirect -d "${DOMAIN}"
fi

echo "" && echo "[INFO] nginx configuration done."