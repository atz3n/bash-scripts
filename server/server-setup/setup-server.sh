#!/bin/bash

set -euo pipefail

###################################################################################################
# CONFIGURATION
###################################################################################################

DOMAIN="<server domain>"
NEW_USER="<new sudo user name>"
PASSWORD="<new sudo user password>" # leave empty to be prompted (avoid passwords on the command line)

# Optional add your ssh public key to the know keys of the new sudo user.
# The known public keys of the root account will be copied to the new sudo user automatically.
# CAUTION: You cannot login to your server if no ssh pub key is known to the new sudo user!!!
# SSH_PUB_KEY_NAME="id_rsa.pub"

INSTALL_DOCKER=false
INSTALL_NGINX=false
INSTALL_LETSENCRYPT=false
INSTALL_FAIL2BAN=false
ENABLE_FIREWALL=false
SKIP_SUDO_USER=false
UPDATE_LOCALE_LANGUAGE=false


###################################################################################################
# PARAMETER PARSING
###################################################################################################

while [[ "$#" -gt 0 ]]; do
    case $1 in
        -h|--help)
            echo "Parameter: [<value> / (flag)]"
            echo "-d or --domain  <server domain>"
            echo "-p or --password  <new sudo user password> (prompted if not set)"
            echo "-u or --user  <new sudo user name>"
            echo "-o or --install-docker  (install docker)"
            echo "-g or --install-nginx  (install nginx)"
            echo "-l or --install-letsencrypt  (install let's encrypt)"
            echo "-f or --install-fail2ban  (install fail2ban)"
            echo "-w or --enable-firewall  (enable ufw firewall, allow ssh/http/https)"
            echo "-s or --skip-sudo-user  (skips the creation of new sudo user)"
            echo "-c or --update-local-language  (updates the profile language)"
            exit 0
            ;;
        -o|--install-docker)
            INSTALL_DOCKER=true
            ;;
        -g|--install-nginx)
            INSTALL_NGINX=true
            ;;
        -l|--install-letsencrypt)
            INSTALL_LETSENCRYPT=true
            ;;
        -f|--install-fail2ban)
            INSTALL_FAIL2BAN=true
            ;;
        -w|--enable-firewall)
            ENABLE_FIREWALL=true
            ;;
        -d|--domain)
            DOMAIN=$2
            shift
            ;;
        -p|--password)
            PASSWORD=$2
            shift
            ;;
        -u|--user)
            NEW_USER=$2
            shift
            ;;
        -s|--skip-sudo-user)
            SKIP_SUDO_USER=true
            ;;
        -c|--update-local-language)
            UPDATE_LOCALE_LANGUAGE=true
            ;;
        *)
            echo "Unknown parameter passed: $1"
            echo "Run with -h or --help for more info"
            exit 1
            ;;
    esac
    shift
done


###################################################################################################
# DEFINES
###################################################################################################

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"


###################################################################################################
# MAIN
###################################################################################################

cd "${HERE}"

if [ "${SKIP_SUDO_USER}" == false ]; then
    if [ -z "${PASSWORD}" ]; then
        read -rsp "[INFO] password for new sudo user '${NEW_USER}': " PASSWORD
        echo ""
    fi

    SSH_PUB_KEY_COMMAND=""
    if [ -n "${SSH_PUB_KEY_NAME:-}" ]; then
        SSH_PUB_KEY_COMMAND="-k ${SSH_PUB_KEY_NAME}"
    fi

    # password is passed via environment instead of the command line
    SUDO_USER_PWD="${PASSWORD}" ./lib/prepare-sudo-user.sh -u "${NEW_USER}" -d "${DOMAIN}" ${SSH_PUB_KEY_COMMAND} -r -q -l
fi

PREPARE_SERVER_FLAGS=""
if [ ${INSTALL_DOCKER} == true ]; then PREPARE_SERVER_FLAGS="-o"; fi
if [ ${INSTALL_NGINX} == true ]; then PREPARE_SERVER_FLAGS="${PREPARE_SERVER_FLAGS} -g"; fi
if [ ${INSTALL_LETSENCRYPT} == true ]; then PREPARE_SERVER_FLAGS="${PREPARE_SERVER_FLAGS} -l"; fi
if [ ${INSTALL_FAIL2BAN} == true ]; then PREPARE_SERVER_FLAGS="${PREPARE_SERVER_FLAGS} -f"; fi
if [ ${ENABLE_FIREWALL} == true ]; then PREPARE_SERVER_FLAGS="${PREPARE_SERVER_FLAGS} -w"; fi
if [ ${UPDATE_LOCALE_LANGUAGE} == true ]; then PREPARE_SERVER_FLAGS="${PREPARE_SERVER_FLAGS} -c"; fi

scp ./lib/prepare-server.sh "${NEW_USER}@${DOMAIN}:"
# clean up the remote copy even if the setup fails midway (the trap covers
# failures; the explicit rm below covers the success path — the trap alone
# would fire too late, because the reboot at the end takes the server down
# before the trap's ssh can run)
trap 'ssh "${NEW_USER}@${DOMAIN}" "rm -f prepare-server.sh" > /dev/null 2>&1 || true' EXIT
ssh -t "${NEW_USER}@${DOMAIN}" "./prepare-server.sh ${PREPARE_SERVER_FLAGS}"
ssh -t "${NEW_USER}@${DOMAIN}" "rm -f prepare-server.sh"

echo "" && echo "[INFO] Done. Server set up. Rebooting now..."
ssh -t "${NEW_USER}@${DOMAIN}" "sudo reboot"