# iDRAC 6 dockerized

<img src="https://i.imgur.com/Sg6qYtT.png" alt="Web interface" width="100%" />

*Web interface*

<img src="https://i.imgur.com/LcD0q2a.png" alt="Guacamole" width="100%" />

*Directly connected to VNC via Guacamole*

## About

Allows access to the iDRAC 6 console without installing Java or messing with Java Web Start. Java is only run inside of the container and access is provided via web interface or directly with VNC.

Container is based on [baseimage-gui](https://github.com/jlesage/docker-baseimage-gui) by [jlesage](https://github.com/jlesage)

# Usage

See the [docker-compose.yml](docker-compose.yml) or use this command:
```
docker run -d \
  -p 5800:5800 \
  -p 5900:5900 \
  -e IDRAC_HOST=idrac1.example.org \
  -e IDRAC_USER=root \
  -e IDRAC_PASSWORD=1234 \
  ghcr.io/second2falcon/docker-idrac6
```
The web interface will be available on port 5800 while the VNC server can be accessed on 5900. Startup might take a few seconds while the Java libraries are downloaded. You can add a volume on /app if you would like to cache them.

### Testing unreleased changes

`latest` is built from `master`. Pull requests from this repository also publish `ghcr.io/second2falcon/docker-idrac6:pr-<number>`. To build another branch, run the *Docker image* workflow from the Actions tab on that branch: it publishes a tag named after the branch (with `/` replaced by `-`, e.g. `fix-foo`).

## Configuration

| Variable       | Description                                  | Required |
|----------------|----------------------------------------------|----------|
|`IDRAC_HOST`| Host for your iDRAC instance. Make sure your instance is reachable with https://<IDRAC_HOST>. See IDRAC_PORT for using custom ports. HTTPS is always used. | Yes |
|`IDRAC_USER`| Username for your iDRAC instance. | Yes |
|`IDRAC_PASSWORD`| Password for your iDRAC instance. | Yes |
|`IDRAC_PORT`| The optional port for the web interface. (443 by default) | No |
|`IDRAC_KEYCODE_HACK`| If you have issues with keyboard input, try setting this to ``true``. See [here](https://github.com/anchor/idrac-kvm-keyboard-fix) for more infos. | No |
|`VIRTUAL_ISO`| Filename of iso located within /vmedia to automount | No |

**For advanced configuration options please take a look [here](https://github.com/jlesage/docker-baseimage-gui#environment-variables).**

The image itself only declares the `IDRAC_*` variables, so tools that list an image's environment (e.g. Proxmox when creating an LXC from this OCI image) stay short. All advanced options still work: just add the variable to the container.

## Docker secrets

Instead of environment variables, the login can be read from [Docker secrets](https://docs.docker.com/compose/how-tos/use-secrets/). This keeps the password out of your compose file, `docker inspect` and the container environment. A secret takes precedence over the matching variable.

| Secret           | Replaces         |
|------------------|------------------|
|`idrac_host`      |`IDRAC_HOST`      |
|`idrac_port`      |`IDRAC_PORT`      |
|`idrac_user`      |`IDRAC_USER`      |
|`idrac_password`  |`IDRAC_PASSWORD`  |

Create one file per secret next to your `docker-compose.yml`, without a trailing newline:
```
printf '%s' 'idrac1.example.org' > idrac_host.txt
printf '%s' 'root' > idrac_user.txt
printf '%s' 'your-password' > idrac_password.txt
```

The files are read by the container user (UID/GID `1000` by default, see `USER_ID`/`GROUP_ID`), not by root, so give that user access:
```
chown 1000:1000 idrac_*.txt
chmod 400 idrac_*.txt
```

Then reference them in `docker-compose.yml` and drop the `IDRAC_*` variables (see the `idrac2` service in [docker-compose.yml](docker-compose.yml)):
```yaml
services:
  idrac:
    image: ghcr.io/second2falcon/docker-idrac6
    secrets:
      - idrac_host
      - idrac_user
      - idrac_password

secrets:
  idrac_host:
    file: ./idrac_host.txt
  idrac_user:
    file: ./idrac_user.txt
  idrac_password:
    file: ./idrac_password.txt
```

On startup the log shows `Using Docker secret for IDRAC_PASSWORD` for each secret that was picked up.

Without Swarm these are plain read-only file mounts, not encrypted, so never commit the `.txt` files. The password is also still passed to the iDRAC viewer on its command line, so it is visible in `ps` to anyone with a shell on the Docker host.

## Volumes

| Path       | Description                                  | Required |
|------------|----------------------------------------------|----------|
|`/app`| Libraries downloaded from your iDRAC instance will be stored here. Add a volume to cache those files for a faster container startup. | No |
|`/vmedia`| Can be used to allow virtual media to be mounted. | No |
|`/screenshots`| Screenshots taken from the virtual console can be stored here. | No |

Make sure the container user has read & write permission to these folders on the host. [More info here](https://github.com/jlesage/docker-baseimage-gui#usergroup-ids).

Create the folders before the first start. Otherwise Docker creates them owned by root and the download fails with `Permission denied`:
```
mkdir -p app media screenshots
chown 1000:1000 app media screenshots
```

## Issues & limitations

* ~Libraries are not loaded correctly~
  * ~Causes error message on start~
  * ~"Pass all keystrokes to server", "Single Cursor" and "Virtual Media" is not available until fixed~
* User preferences are only kept across restarts if `/app` is a volume (stored in `/app/.java`)
* VNC starts with default 1024x768 resolution instead of fullscreen
  * Use "View" -> "Full Screen" to work around this issue
* Keyboard layout can't be changed
* Legacy TLS is re-enabled for the viewer JVM only
  * iDRAC 6 needs TLS 1.0 and weak (MD5/SHA1, 1024-bit) certificates, so `jdk.tls.disabledAlgorithms` and `jdk.certpath.disabledAlgorithms` are cleared via [idrac.java.security](idrac.java.security). An expired iDRAC certificate is not checked by the viewer.
* Only one iDRAC server can be accessed with a single instance
  * Run multiple containers to work around this issue (e.g. srv1.idrac.example.org, srv2.idrac.example.org)
