#!/bin/bash

set -euo pipefail

###################################################################################################
# DEFAULT CONFIGURATION
###################################################################################################

USER_NAME="<default name of new sudo user>"
USER_PASSWORD="" # read from stdin if not set via -p


###################################################################################################
# PARAMETER PARSING
###################################################################################################

while getopts "h?u:p:" opt; do
    case "$opt" in
    h|\?)
        echo "Description:"
        echo "This script creates a sudo user and locks the root account."
        echo "You can use it with or without parameters in any combination."
        echo "If no parameter is specified, the default value set in the script is used."
        echo ""
        echo "Usage:"
        echo "As explained above, you don't have to use all or at least one parameter "
        echo "if you do your configuration with the default parameter inside the script."
        echo ""
        echo "$(basename "$0") -u <user name> [-p <password>]"
        echo "If -p is omitted, the password is read from stdin."
        echo ""
        echo "Parameter: [<value> / (flag)]"
        echo "-u  <user name>"
        echo "-p  <password> (or pipe it via stdin)"
        exit 0
        ;;
    u)  USER_NAME=$OPTARG
        ;;
    p)  USER_PASSWORD=$OPTARG
        ;;
    esac
done


###################################################################################################
# MAIN
###################################################################################################

if [ -z "${USER_PASSWORD}" ]; then
    # '|| true': a password without trailing newline makes read hit EOF and
    # return non-zero — the variable is still set, so don't let set -e kill us
    IFS= read -r USER_PASSWORD || true
fi

if id -u "${USER_NAME}" > /dev/null 2>&1; then
    echo "[INFO] user ${USER_NAME} already exists, skipping creation..."
else
    echo "[INFO] creating user ${USER_NAME}..."
    adduser "${USER_NAME}" --gecos "First Last,RoomNumber,WorkPhone,HomePhone" --disabled-password
fi

echo "[INFO] setting user password..."
printf '%s:%s\n' "${USER_NAME}" "${USER_PASSWORD}" | chpasswd

echo "[INFO] adding user to sudo group..."
usermod -aG sudo "${USER_NAME}"

echo "[INFO] copying public keys..."
mkdir -p "/home/${USER_NAME}/.ssh"
if [ -f /root/.ssh/authorized_keys ]; then
    cp /root/.ssh/authorized_keys "/home/${USER_NAME}/.ssh/authorized_keys"
else
    touch "/home/${USER_NAME}/.ssh/authorized_keys"
fi
chown -R "${USER_NAME}:${USER_NAME}" "/home/${USER_NAME}/.ssh"

# make public keys folder and keys accessible and changeable only by the new user
chmod 700 "/home/${USER_NAME}/.ssh"
chmod 600 "/home/${USER_NAME}/.ssh/authorized_keys"

echo "[INFO] removing public keys from root account (so that root isn't accessable via ssh anymore)..."
rm -f /root/.ssh/authorized_keys

echo "[INFO] ...finished. All things are done. Close connection and login as ${USER_NAME} again..."