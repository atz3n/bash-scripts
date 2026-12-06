#!/bin/bash

set -euo pipefail

###################################################################################################
# DEFAULT CONFIGURATION
###################################################################################################

DOMAIN="dummy"

SUDO_USER_NAME="dummy"
# Prefer passing the password via the SUDO_USER_PWD environment variable
# instead of the command line (visible in ps / shell history).
SUDO_USER_PWD="${SUDO_USER_PWD:-}"

DISABLE_PASSWORD_REQUEST=false # for full automation

# use with caution. If you want to revoke your decision later, you manually need to edit /etc/ssh/sshd_config
DISABLE_ROOT_LOGIN=false
DISABLE_PASSWORD_LOGIN=false

SSH_PUB_KEY_NAME=""


###################################################################################################
# PARAMETER PARSING
###################################################################################################

while getopts "h?u:p:d:k:r?l?q?" opt; do
    case "$opt" in
    h|\?)
        echo "Parameter: [<value> / (flag)]"
        echo "-u  <user>"
        echo "-p  <password> (or set the SUDO_USER_PWD env variable; prompted if empty)"
        echo "-d  <domain>"
        echo "-q  (disable password request)"
        echo "-r  (disable root login)"
        echo "-l  (disable password login)"
        echo "-k  <ssh public key name>"
        exit 0
        ;;
    u)  SUDO_USER_NAME=$OPTARG
        ;;
    p)  SUDO_USER_PWD=$OPTARG
        ;;
    d)  DOMAIN=$OPTARG
        ;;
    q)  DISABLE_PASSWORD_REQUEST=true
        ;;
    r)  DISABLE_ROOT_LOGIN=true
        ;;
    l)  DISABLE_PASSWORD_LOGIN=true
        ;;
    k)  SSH_PUB_KEY_NAME=$OPTARG
        ;;
    esac
done


###################################################################################################
# DEFINES
###################################################################################################

LIB_FOLDER_PATH="./lib"
CREATE_SUDO_USER_SCRIPT_NAME="create-sudo-user.sh"

SSHD_HARDENING_DROPIN="/etc/ssh/sshd_config.d/99-hardening.conf"


###################################################################################################
# MAIN
###################################################################################################

if [ -z "${SUDO_USER_PWD}" ]; then
    read -rsp "[INFO] password for new sudo user '${SUDO_USER_NAME}': " SUDO_USER_PWD
    echo ""
fi

if [ -n "${SSH_PUB_KEY_NAME}" ]; then
    echo "[INFO] getting ssh pubkey..."
    SSH_PUB_KEY=$(cat ~/.ssh/${SSH_PUB_KEY_NAME})
fi

echo "" && echo "[INFO] resetting server's ssh pubkey..."
# dig may not be installed; fall back to getent. An IP literal resolves to nothing.
if command -v dig > /dev/null 2>&1; then
    SERVER_IP=$(dig +short "${DOMAIN}" 2>/dev/null | head -1 || true)
else
    SERVER_IP=$(getent hosts "${DOMAIN}" 2>/dev/null | awk '{print $1}' | head -1 || true)
fi

if [ -n "${SERVER_IP}" ]; then
    ssh-keygen -f "${HOME}/.ssh/known_hosts" -R "${SERVER_IP}" > /dev/null 2>&1 || true
fi
ssh-keygen -f "${HOME}/.ssh/known_hosts" -R "${DOMAIN}" > /dev/null 2>&1 || true


# CAUTION: The sudo user is created FIRST and root login is disabled only afterwards.
# This way a failure while creating the user cannot lock you out of the server.
# Everything runs in ONE root@ session, because create-sudo-user.sh removes
# root's authorized_keys as its last step — any separate root@ connection
# afterwards would be rejected.

echo "" && echo "[INFO] copying sudo user script to server..."
scp "${LIB_FOLDER_PATH}/${CREATE_SUDO_USER_SCRIPT_NAME}" root@${DOMAIN}:

echo "" && echo "[INFO] creating new sudo user..."
REMOTE_CMD="./${CREATE_SUDO_USER_SCRIPT_NAME} -u ${SUDO_USER_NAME}"

if [ -n "${SSH_PUB_KEY:-}" ]; then
    REMOTE_CMD="${REMOTE_CMD} && printf '%s\n' '${SSH_PUB_KEY}' >> /home/${SUDO_USER_NAME}/.ssh/authorized_keys"
fi

if [ ${DISABLE_ROOT_LOGIN} == true ] || [ ${DISABLE_PASSWORD_LOGIN} == true ]; then
    echo "" && echo "[INFO] hardening ssh config..."
    REMOTE_CMD="${REMOTE_CMD} && mkdir -p /etc/ssh/sshd_config.d"
    REMOTE_CMD="${REMOTE_CMD} && { grep -qE '^Include[[:space:]]+/etc/ssh/sshd_config\.d/' /etc/ssh/sshd_config || sed -i '1s|^|Include /etc/ssh/sshd_config.d/*.conf\n|' /etc/ssh/sshd_config; }"
    REMOTE_CMD="${REMOTE_CMD} && : > ${SSHD_HARDENING_DROPIN}"
    if [ ${DISABLE_ROOT_LOGIN} == true ]; then
        REMOTE_CMD="${REMOTE_CMD} && echo 'PermitRootLogin no' >> ${SSHD_HARDENING_DROPIN}"
    fi
    if [ ${DISABLE_PASSWORD_LOGIN} == true ]; then
        REMOTE_CMD="${REMOTE_CMD} && echo 'PasswordAuthentication no' >> ${SSHD_HARDENING_DROPIN}"
    fi
    # validate the config before reloading, otherwise sshd could end up unreachable
    REMOTE_CMD="${REMOTE_CMD} && sshd -t && systemctl reload ssh"
fi

# password is piped via stdin so it never appears in the remote command line
printf '%s\n' "${SUDO_USER_PWD}" | ssh root@${DOMAIN} "${REMOTE_CMD}"

# disable password for full automation
if [ ${DISABLE_PASSWORD_REQUEST} == true ]; then
    echo "" && echo "[INFO] disabling sudo user password request..."
    # sudo -S reads the password from stdin (first line), so it never appears
    # in the remote command line either
    printf '%s\n' "${SUDO_USER_PWD}" | ssh ${SUDO_USER_NAME}@${DOMAIN} "sudo -S sh -c 'echo \"${SUDO_USER_NAME} ALL=(ALL) NOPASSWD: ALL\" > /etc/sudoers.d/${SUDO_USER_NAME} && chmod 440 /etc/sudoers.d/${SUDO_USER_NAME} && visudo -c'"
fi