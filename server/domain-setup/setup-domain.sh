#!/bin/bash

set -euo pipefail

###################################################################################################
# DEFAULT CONFIGURATION
###################################################################################################

DOMAIN_USER="<sudo user name>"

DOMAIN="<application domain>"
APPLICATION_PORT="<application port>"

ALLOW_WEBSOCKET=false


###################################################################################################
# PARAMETER PARSING
###################################################################################################

while [[ "$#" -gt 0 ]]; do
    case $1 in
        -h|--help)
            echo "Parameter: [<value> / (flag)]"
            echo "-d or --domain  <new application domain>"
            echo "-p or --port  <new application port>"
            echo "-u or --user  <sudo user name>"
            echo "-w or --allow-websocket  (allow websocket connection)"
            exit 0
            ;;
        -w|--allow-websocket)
            ALLOW_WEBSOCKET=true
            ;;
        -d|--domain)
            DOMAIN=$2
            shift
            ;;
        -p|--port)
            APPLICATION_PORT=$2
            shift
            ;;
        -u|--user)
            DOMAIN_USER=$2
            shift
            ;;
        *)
            echo "Unknown parameter passed: $1"
            echo "Run with -h or --help for more info"
            exit 1
            ;;
    esac
    shift
done

if [ "${DOMAIN}" = "<application domain>" ] || [ "${APPLICATION_PORT}" = "<application port>" ] || [ "${DOMAIN_USER}" = "<sudo user name>" ]; then
    echo "ERROR: user, domain and port must all be set (via -u, -d, -p or in the script configuration)."
    exit 1
fi


###################################################################################################
# DEFINES
###################################################################################################

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"


###################################################################################################
# MAIN
###################################################################################################

cd "${HERE}"

WEBSOCKET_FLAG=""
if [ ${ALLOW_WEBSOCKET} == true ]; then WEBSOCKET_FLAG="-w"; fi

scp ./lib/nginx-config.sh "${DOMAIN_USER}@${DOMAIN}:"
# clean up the remote copy even if the setup fails midway
trap 'ssh "${DOMAIN_USER}@${DOMAIN}" "rm -f nginx-config.sh" > /dev/null 2>&1 || true' EXIT
ssh -t "${DOMAIN_USER}@${DOMAIN}" "./nginx-config.sh -d ${DOMAIN} -p ${APPLICATION_PORT} ${WEBSOCKET_FLAG}"

echo "" && echo "[INFO] Done. Domain set up."