# mbentley/teamspeak

docker image for TeamSpeak 3 Server
based off of `debian:trixie`

> [!WARNING]
> The Alpine variant is deprecated: TeamSpeak no longer publishes an Alpine build of the server. `latest` and `3` now point to the Debian variant, and the `alpine` and `3-alpine` tags print an error and exit. See [Alpine deprecation and migration](#alpine-deprecation-and-migration).

> [!IMPORTANT]
> TeamSpeak 3.15.0 changed how the server is configured and updates the database in a way that can't be undone. Existing setups keep working, but read [Upgrading to TeamSpeak 3.15.0](#upgrading-to-teamspeak-3150) before you pull the new image.

## Tags

> [!NOTE]
> Version tags are not immutable. A tag like `3.15.0-debian` keeps getting rebuilt with base image and security updates for as long as 3.15.0 is the current TeamSpeak release. Once a newer release comes out, the old version tag stops being updated and keeps its last build. To lock in an exact image, pin by digest (e.g. `mbentley/teamspeak@sha256:...`).

| Tag | Variant | Description |
| --- | ------- | ----------- |
| `latest`, `debian` | Debian | Most recent release |
| `<major>`, `<major>-debian` (e.g. `3`, `3-debian`) | Debian | Latest release within a major version |
| `<major>.<minor>`, `<major>.<minor>-debian` (e.g. `3.15`, `3.15-debian`) | Debian | Latest release within a minor version |
| `<major>.<minor>.<bugfix>`, `<major>.<minor>.<bugfix>-debian` (e.g. `3.15.0`, `3.15.0-debian`) | Debian | A specific release |
| `alpine`, `<major>-alpine` (e.g. `3-alpine`) | Alpine | **Deprecated**; prints an error and exits. See [Alpine deprecation and migration](#alpine-deprecation-and-migration) |
| `<major>.<minor>`, `<major>.<minor>-alpine`, `<major>.<minor>.<bugfix>`, `<major>.<minor>.<bugfix>-alpine` (up to `3.13` and `3.13.9`) | Alpine | **Deprecated**; the last Alpine builds, no longer updated |

For the latest tag data, see [the tag list on Docker Hub](https://hub.docker.com/r/mbentley/teamspeak/tags).

> [!NOTE]
> This Dockerfile will _always_ include the very latest version of TS3 available.  For updates, re-pull the image and re-create the container, with your persistent data stored outside of the container.

To pull this image:
`docker pull mbentley/teamspeak`

Example usage (no persistent storage; for testing only - you will lose your data when the container is removed):

```bash
docker run -d --name teamspeak \
  -e PUID=503 \
  -e PGID=503 \
  -e TS3SERVER_GDPR_SAVE=false \
  -e TSSERVER_LICENSE_ACCEPTED=accept \
  -p 9987:9987/udp -p 30033:30033 \
  mbentley/teamspeak
```

## License Agreement

The license agreement must be accepted before you can run TeamSpeak.  To accept the agreement, you need to do one of the following:

- Add the following to your run command: `-e TSSERVER_LICENSE_ACCEPTED=accept` to pass an environment variable
- Add a command line parameter at the end of your run command to accept the license: `--accept-license`
- Create a file named `.tsserver_license_accepted` in the persistent storage directory
- Set `accept-license: 1` in your [config file](#use-a-config-file)

The TeamSpeak 3.13 methods (`-e TS3SERVER_LICENSE=accept`, `license_accepted=1` and `.ts3server_license_accepted`) still work, but they make the image start TeamSpeak in its 3.13 compatibility mode. See [Upgrading to TeamSpeak 3.15.0](#upgrading-to-teamspeak-3150).

## Advanced usage with persistent storage

1. On your host, create necessary directories, files, and set permissions:

    - `mkdir -p /data/teamspeak`
    - `chown -R 503:503 /data/teamspeak`

1. Start container:

    ```bash
    docker run -d --restart=always --name teamspeak \
      -e PUID=503 \
      -e PGID=503 \
      -e TS3SERVER_GDPR_SAVE=false \
      -e TSSERVER_LICENSE_ACCEPTED=accept \
      -p 9987:9987/udp -p 30033:30033 \
      -v /data/teamspeak:/data \
      mbentley/teamspeak
    ```

In order to get the credentials for your TS server, check the container logs on the first start. They show the `serveradmin` query login and password, its API key, and your `ServerAdmin` privilege key.

## Setting a custom UID and GID

In order to set a custom UID and GID of the teamspeak user/group, set the `PUID` and `PGID` environment variables as necessary.  Both default to `503` if not specified.

## Disabling IP logging for GDPR

In order to disable client IP address logging to adhere to GDPR, set `TS3SERVER_GDPR_SAVE` to `true`.  It defaults to `false`.

## ServerQuery

All ServerQuery interfaces are disabled by default. Enable the ones you use and publish their ports:

| Interface | Environment variable | Option | Default port |
| --------- | -------------------- | ------ | ------------ |
| Raw (telnet) | `TSSERVER_QUERY_RAW_ENABLED=1` | `--query-raw-enable=1` | `10011` |
| SSH | `TSSERVER_QUERY_SSH_ENABLED=1` | `--query-ssh-enable=1` | `10022` |
| Web Query (HTTP) | `TSSERVER_QUERY_HTTP_ENABLED=1` | `--query-http-enable=1` | `10080` |

For example, add `-e TSSERVER_QUERY_RAW_ENABLED=1 -p 10011:10011` to your run command for the raw query. To set the `serveradmin` password, use `-e TSSERVER_QUERY_ADMIN_PASSWORD=<password>`. It resets the password on every start while it's set.

## Additional Parameters

Every server option can be passed after the Docker image name (e.g. `--default-voice-port 9987`), set as a `TSSERVER_*` environment variable, or written to a [config file](#use-a-config-file). To list them all, with their environment variables and defaults:

```bash
docker run -t --rm --entrypoint /opt/teamspeak/ts3server mbentley/teamspeak --help
```

For more detail, see the `TeamSpeak Server - Quickstart Guide`, which ships with the image and can be viewed with:

```bash
docker run -t --rm --entrypoint cat mbentley/teamspeak /opt/teamspeak/doc/server_quickstart.md
```

## Example directly passing parameters

```bash
docker run -d --restart=always --name teamspeak \
  -e PUID=503 \
  -e PGID=503 \
  -e TS3SERVER_GDPR_SAVE=false \
  -e TSSERVER_LICENSE_ACCEPTED=accept \
  -p 9987:9987/udp -p 30033:30033 -p 10011:10011 -p 10022:10022 \
  -v /data/teamspeak:/data \
  mbentley/teamspeak \
  --query-raw-enable=1 --query-ssh-enable=1
```

## Use a config file

TeamSpeak reads its settings from `tsserver.yaml`. A `tsserver.yaml` in the persistent storage directory is used automatically.

1. Create directory, set permissions:

    ```bash
    mkdir -p /data/teamspeak
    chown -R 503:503 /data/teamspeak
    ```

1. Start the container once with `--config-file /data/tsserver.yaml --write-config-file` and the options you want to keep. TeamSpeak writes every setting to the file, then keeps running with them:

    ```bash
    docker run -d --restart=always --name teamspeak \
      -e PUID=503 \
      -e PGID=503 \
      -p 9987:9987/udp -p 30033:30033 -p 10011:10011 -p 10022:10022 \
      -v /data/teamspeak:/data \
      mbentley/teamspeak \
      --config-file /data/tsserver.yaml --write-config-file \
      --accept-license --query-raw-enable=1 --query-ssh-enable=1
    ```

    > [!NOTE]
    > Pass `--config-file /data/tsserver.yaml` when writing the file. TeamSpeak won't write its default `tsserver.yaml` in the server directory, because the image links that name to the persistent storage directory.

1. Edit `/data/teamspeak/tsserver.yaml` as needed. To use it from now on, re-create the container without the options from the last step:

    ```bash
    docker run -d --restart=always --name teamspeak \
      -e PUID=503 \
      -e PGID=503 \
      -p 9987:9987/udp -p 30033:30033 -p 10011:10011 -p 10022:10022 \
      -v /data/teamspeak:/data \
      mbentley/teamspeak
    ```

## Upgrading to TeamSpeak 3.15.0

TeamSpeak 3.15.0 is a larger step than earlier updates. TeamSpeak's full upgrade guide ships with the image and can be viewed with:

```bash
docker run -t --rm --entrypoint cat mbentley/teamspeak /opt/teamspeak/doc/server_upgrade.txt
```

### The database update can't be undone

On its first start, 3.15.0 updates the database, and a 3.13 server can't start on it afterwards.

- **SQLite (the default):** on the first start of 3.15.0 against a 3.13 database, the image copies `ts3server.sqlitedb` to `backup-pre-3.15/` in your persistent storage directory before TeamSpeak updates it. It's still a good idea to back up the whole directory yourself first.
- **MariaDB or PostgreSQL:** make a dump of the database before the first start.

To go back to 3.13, stop the container, delete `ts3server.sqlitedb`, `ts3server.sqlitedb-wal` and `ts3server.sqlitedb-shm` from your persistent storage directory, copy every file from `backup-pre-3.15/` back in their place, and start `mbentley/teamspeak:3.13.9-debian`.

### Existing setups keep working

TeamSpeak 3.15.0 refuses the 3.13 `name=value` parameters, `ts3server.ini` and the `TS3SERVER_*` environment variables. When the image finds settings in the 3.13 form, it starts TeamSpeak through its `ts3server_migrate.sh --run` script, which converts them on every start. It also keeps what 3.13 enabled by default: the raw, SSH and HTTP ServerQuery interfaces and permission hints. The container log shows the converted settings. The image does this when it finds any of the following:

- `-e TS3SERVER_LICENSE=accept`
- `name=value` parameters after the image name, such as `license_accepted=1`, `serveradmin_password=...` or `inifile=/data/ts3server.ini`
- `.ts3server_license_accepted` in the persistent storage directory, when there's no `tsserver.yaml`

`TS3SERVER_GDPR_SAVE`, `PUID` and `PGID` belong to this image and are unchanged.

### Switching to the new form

Converting your settings once is the better choice. Then TeamSpeak starts directly with your settings, nothing is converted on each start, and you can use the new options.

1. Stop the container and write `tsserver.yaml` to your persistent storage directory. Pass the same `name=value` parameters you start the container with, plus `license_accepted=1`:

    ```bash
    docker run --rm -u 503:503 -w /data \
      -v /data/teamspeak:/data \
      --entrypoint /opt/teamspeak/ts3server_migrate.sh \
      mbentley/teamspeak \
      license_accepted=1 inifile=/data/ts3server.ini
    ```

    Use your `PUID` and `PGID` for `-u`. Leave out `inifile=...` if you don't use one. The script prints the settings it wrote and anything it couldn't convert. `serveradmin_password` isn't written to the file; use `-e TSSERVER_QUERY_ADMIN_PASSWORD=<password>` for it if you need it.

1. Re-create the container without `-e TS3SERVER_LICENSE=accept` and without the `name=value` parameters. `ts3server.ini` and `.ts3server_license_accepted` are ignored once `tsserver.yaml` exists, so you can delete them.

### Other changes

- All ServerQuery interfaces are off by default in the new form. See [ServerQuery](#serverquery).
- Log files are named `tsserver_*` instead of `ts3server_*`, and are only readable by the owner and the group. Adapt any log rotation, monitoring, or fail2ban patterns.
- TSDNS is no longer part of TeamSpeak, so port `41144` can be removed from your run command.
- The SSH query host key (`ssh_host_rsa_key`) is now kept in the persistent storage directory, so it no longer changes when the container is re-created.

## Alpine deprecation and migration

Starting with TeamSpeak 3.15.0, TeamSpeak no longer publishes an Alpine (musl) build of the server, and the regular Linux build does not run on Alpine (not even with `gcompat`). The Alpine variant of this image can't be updated any more:

- `latest` and `3` now point to the Debian variant. If you use one of them, you're moved over on your next pull, with nothing to change. The Debian variant runs TeamSpeak 3.15.0, so read [Upgrading to TeamSpeak 3.15.0](#upgrading-to-teamspeak-3150) first, and back up your persistent data directory before you pull.
- `alpine` and `3-alpine` now contain a small image that prints an error pointing here and exits. This is intentional: it keeps existing installs from silently running a server that no longer gets updates.

The last Alpine build is TeamSpeak 3.13.9 (`3.13.9-alpine`). It stays on Docker Hub but gets no more updates.

### Migrating to the Debian variant

Both variants use the same `/data` volume layout, environment variables (`PUID`, `PGID`, `TS3SERVER_GDPR_SAVE`, `TS3SERVER_LICENSE`), and ports, so switching is just a change of tag:

1. Stop your container and back up your persistent data directory (e.g. `/data/teamspeak`).
1. Change the image from `mbentley/teamspeak:alpine` to `mbentley/teamspeak`, or from `mbentley/teamspeak:3-alpine` to `mbentley/teamspeak:3`.
1. Keep the same volume, `PUID`/`PGID`, environment variables, and ports, then re-create the container.

On its first start, the Debian variant updates your database for TeamSpeak 3.15.0 (after backing up a SQLite database), and your existing settings keep working. See [Upgrading to TeamSpeak 3.15.0](#upgrading-to-teamspeak-3150) for the details, and for how to switch to the new form.

> [!NOTE]
> The Alpine variant ignored `PGID` and gave the `teamspeak` group the same ID as `PUID`. The Debian variant uses `PGID`, and changes the group ownership of your persistent data directory to it on start.

If you can't migrate right away, pin `mbentley/teamspeak:3.13.9-alpine` temporarily. It no longer receives TeamSpeak or base image updates, so plan to move to the Debian variant.
