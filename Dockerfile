FROM jlesage/baseimage-gui:debian-13-v4 AS build

ENV APP_NAME="iDRAC 6"  \
    IDRAC_PORT=443      \
    DISPLAY_WIDTH=1281   \
    DISPLAY_HEIGHT=1045

COPY keycode-hack.c /keycode-hack.c

RUN APP_ICON_URL=https://raw.githubusercontent.com/DomiStyle/docker-idrac6/master/icon.png && \
    install_app_icon.sh "$APP_ICON_URL"

RUN apt-get update && \
    apt-get install -y gnupg ca-certificates curl libx11-dev gcc xdotool && \
    curl -s https://repos.azul.com/azul-repo.key | gpg --dearmor -o /usr/share/keyrings/azul.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/azul.gpg] https://repos.azul.com/zulu/deb stable main" > /etc/apt/sources.list.d/zulu.list && \
    apt-get update && \
    apt-get install -y zulu8-jdk && \
    gcc -o /keycode-hack.so /keycode-hack.c -shared -s -ldl -fPIC && \
    apt-get remove -y gcc gnupg && \
    apt-get autoremove -y && \
    rm -rf /var/lib/apt/lists/* && \
    rm /keycode-hack.c

RUN mkdir /app && \
    chown ${USER_ID}:${GROUP_ID} /app

COPY idrac.java.security /idrac.java.security
COPY startapp.sh /startapp.sh
COPY mountiso.sh /mountiso.sh

# Turn every inherited ENV default into an /etc/cont-env.d file. The base
# image's /init loads those only for variables that are still unset, so
# anything set on the container still wins, but the image config no longer
# lists ~40 variables (Proxmox shows them all when an OCI image becomes an LXC).
RUN env | cut -d= -f1 | grep -vxE 'PATH|HOME|HOSTNAME|PWD|SHLVL|_|IDRAC_.*' | \
    while read -r var; do printenv "$var" > "/etc/cont-env.d/$var"; done

# ponytail: FROM scratch flattens the image to one layer, the only way to drop
# inherited ENV; re-declare the base image's runtime config by hand.
FROM scratch
COPY --from=build / /
ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/opt/base/sbin:/opt/base/bin \
    IDRAC_HOST=     \
    IDRAC_USER=     \
    IDRAC_PASSWORD= \
    IDRAC_PORT=443
EXPOSE 5800 5900
VOLUME ["/config"]
WORKDIR /app
CMD ["/init"]
