#!/bin/sh

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

echo "Starting"

if [ -f "/run/secrets/idrac_host" ]; then
    echo "Using Docker secret for IDRAC_HOST"
    IDRAC_HOST="$(cat /run/secrets/idrac_host)"
fi

if [ -f "/run/secrets/idrac_port" ]; then
    echo "Using Docker secret for IDRAC_PORT"
    IDRAC_PORT="$(cat /run/secrets/idrac_port)"
fi

if [ -f "/run/secrets/idrac_user" ]; then
    echo "Using Docker secret for IDRAC_USER"
    IDRAC_USER="$(cat /run/secrets/idrac_user)"
fi

if [ -f "/run/secrets/idrac_password" ]; then
    echo "Using Docker secret for IDRAC_PASSWORD"
    IDRAC_PASSWORD="$(cat /run/secrets/idrac_password)"
fi

if [ -z "${IDRAC_HOST}" ]; then
    echo "${RED}Please set a proper idrac host with IDRAC_HOST${NC}"
    sleep 2
    exit 1
fi

if [ -z "${IDRAC_PORT}" ]; then
    echo "${RED}Please set a proper idrac port with IDRAC_PORT${NC}"
    sleep 2
    exit 1
fi

if [ -z "${IDRAC_USER}" ]; then
    echo "${RED}Please set a proper idrac user with IDRAC_USER${NC}"
    sleep 2
    exit 1
fi

if [ -z "${IDRAC_PASSWORD}" ]; then
    echo "${RED}Please set a proper idrac password with IDRAC_PASSWORD${NC}"
    sleep 2
    exit 1
fi

echo "Environment ok"

cd /app

if [ ! -d "lib" ]; then
    echo "Creating library folder"
    mkdir lib
fi

# download DEST NAME [ALT_NAME...]: fetch /software/NAME from the iDRAC, trying each name in turn
download() {
    dest="$1"
    shift
    for name in "$@"; do
        echo "Downloading ${name}"
        # ponytail: SECLEVEL=0 + --tlsv1 so OpenSSL 3 still talks to old iDRAC6 web servers (TLS 1.0, 1024-bit keys/DH)
        # Download to .part and require a zip header, so a failed or HTML error download never gets cached as a jar
        if curl -fsSk --tlsv1 --ciphers 'DEFAULT:@SECLEVEL=0' -o "${dest}.part" "https://${IDRAC_HOST}:${IDRAC_PORT}/software/${name}" \
            && [ "$(head -c 2 "${dest}.part")" = "PK" ]; then
            mv "${dest}.part" "${dest}"
            return 0
        fi
        echo "${RED}Could not download ${name}${NC}"
    done
    rm -f "${dest}.part"
    echo "${RED}Failed to download ${dest}, please check your settings${NC}"
    sleep 2
    exit 2
}

[ -f avctKVM.jar ] || download avctKVM.jar avctKVM.jar
# Some firmware only ships the non-64 file names (upstream DomiStyle/docker-idrac6#87)
[ -f lib/avctKVMIOLinux64.jar ] || download lib/avctKVMIOLinux64.jar avctKVMIOLinux64.jar avctKVMIOLinux.jar
[ -f lib/avctVMLinux64.jar ] || download lib/avctVMLinux64.jar avctVMLinux64.jar avctVMLinux.jar

cd lib

if [ ! -f lib/avctKVMIOLinux64.so ]; then
    echo "Extracting avctKVMIOLinux64"

    jar -xf avctKVMIOLinux64.jar
fi

if [ ! -f lib/avctVMLinux64.so ]; then
    echo "Extracting avctVMLinux64"

    jar -xf avctVMLinux64.jar
fi

cd /app

echo "${GREEN}Initialization complete, starting virtual console${NC}"

if [ -n "$IDRAC_KEYCODE_HACK" ]; then
    echo "Enabling keycode hack"

    export LD_PRELOAD=/keycode-hack.so
fi
exec java -cp avctKVM.jar -Djava.security.properties=/idrac.java.security -Djava.util.prefs.userRoot=/app/.java -Djava.library.path="./lib" com.avocent.idrac.kvm.Main ip=${IDRAC_HOST} kmport=5900 vport=5900 user=${IDRAC_USER} passwd=${IDRAC_PASSWORD} apcp=1 version=2 vmprivilege=true "helpurl=https://${IDRAC_HOST}:443/help/contents.html" &

# If an iso exists at the specified location, mount it
[ -f "/vmedia/$VIRTUAL_ISO" ] && /mountiso.sh
wait