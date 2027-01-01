#!/bin/sh

set -e

# set default variables
PUID="${PUID:-503}"
PGID="${PGID:-503}"
TS_DIRECTORY="${TS_DIRECTORY:-}"

# determine which OS we are running so we can create the user & group using the right tools
case "$(. /etc/os-release; echo "${ID}")" in
  alpine)
    # set the su program
    SU_APP="su-exec"

    if id -u teamspeak > /dev/null 2>&1
    then
      echo "INFO: User exists; skipping creation"
    else
      echo "INFO: User doesn't exist; creating..."
      adduser -u "${PUID}" -g "${PGID}" -h "${TS_DIRECTORY}" -D teamspeak
    fi
    ;;
  debian)
    # set the su program
    SU_APP="gosu"

    if id -u teamspeak > /dev/null 2>&1
    then
      echo "INFO: User exists; skipping creation"
    else
      echo "INFO: User doesn't exist; creating..."
      groupadd -g "${PGID}" teamspeak
      useradd -u "${PUID}" -g "${PGID}" -d "${TS_DIRECTORY}" teamspeak
    fi
    ;;
  *)
    echo "ERROR: unsupported OS detected"
    exit 1
    ;;
esac

# create data directory, if needed
test -d /data || mkdir /data && chown -R teamspeak:teamspeak /data

# set user/group ownership on the TS_DIRECTORY directory
chown -R teamspeak:teamspeak "${TS_DIRECTORY}"

# create directory for teamspeak files
test -d /data/files || mkdir -p /data/files && chown teamspeak:teamspeak /data/files

# create directory for teamspeak logs
test -d /data/logs || mkdir -p /data/logs && chown teamspeak:teamspeak /data/logs

# create the query allow/deny lists with TeamSpeak's defaults, if needed; 3.15.0 and newer won't create them through the symlinks below and shut down when they can't be loaded
if [ ! -e /data/query_ip_allowlist.txt ]
then
  printf '127.0.0.1\n::1\n' > /data/query_ip_allowlist.txt
  chown teamspeak:teamspeak /data/query_ip_allowlist.txt
fi

if [ ! -e /data/query_ip_denylist.txt ]
then
  touch /data/query_ip_denylist.txt
  chown teamspeak:teamspeak /data/query_ip_denylist.txt
fi

# create symlinks for all files and directories in the persistent data directory
cd "${TS_DIRECTORY}"
for i in /data/*
do
  ln -sf "${i}" .
done

# remove broken symlinks
find -L "${TS_DIRECTORY}" -type l -delete

# create symlinks for static files (the ones TeamSpeak creates itself, so they end up in the persistent data directory)
STATIC_FILES="query_ip_whitelist.txt query_ip_blacklist.txt query_ip_allowlist.txt query_ip_denylist.txt ts3server.ini ts3server.sqlitedb ts3server.sqlitedb-shm ts3server.sqlitedb-wal .ts3server_license_accepted .tsserver_license_accepted ssh_host_rsa_key"

for i in ${STATIC_FILES}
do
  ln -sf /data/"${i}" .
done

# TeamSpeak 3.15.0 and newer ship ts3server_migrate.sh; an older version (pinned with TS_SERVER_VER) is started as before
if [ -x "${TS_DIRECTORY}/ts3server_migrate.sh" ]
then
  # 3.15.0 updates the database on its first start and that can't be undone, so keep a copy of a SQLite database that 3.15.0 or newer hasn't started yet (those name their logs tsserver_* instead of ts3server_*)
  DB_BACKUP_DIRECTORY="/data/backup-pre-3.15"
  if [ -f /data/ts3server.sqlitedb ] && [ ! -e "${DB_BACKUP_DIRECTORY}" ] && ! ls /data/logs/tsserver_* > /dev/null 2>&1
  then
    echo "INFO: Backing up the TeamSpeak 3.13 database to ${DB_BACKUP_DIRECTORY} before it is updated for 3.15..."
    mkdir "${DB_BACKUP_DIRECTORY}"
    for DB_FILE in ts3server.sqlitedb ts3server.sqlitedb-shm ts3server.sqlitedb-wal
    do
      if [ -f "/data/${DB_FILE}" ]
      then
        cp -p "/data/${DB_FILE}" "${DB_BACKUP_DIRECTORY}/${DB_FILE}"
      fi
    done
    chown -R teamspeak:teamspeak "${DB_BACKUP_DIRECTORY}"
  fi

  # the runscript starts ts3server directly, or through 'ts3server_migrate.sh --run' when it finds settings in the 3.13 form (name=value parameters, TS3SERVER_LICENSE, .ts3server_license_accepted without a tsserver.yaml); that converts them on every start and keeps what 3.13 enabled by default (raw/SSH/HTTP ServerQuery, permission hints)
  TS_START_COMMAND="./ts3server_minimal_runscript.sh"
else
  TS_START_COMMAND="./ts3server"
fi

# check to see if license agreement method has been passed (this doesn't validate the license agreement acceptance; just a basic check)
if [ "${TSSERVER_LICENSE_ACCEPTED}" = "accept" ] || [ "${TSSERVER_LICENSE_ACCEPTED}" = "1" ] || [ -f "${TS_DIRECTORY}/.tsserver_license_accepted" ] || echo "$*" | grep -q -- "--accept-license" || grep -q -E '^[[:space:]]*accept-license:[[:space:]]*(1|accept)' "${TS_DIRECTORY}/tsserver.yaml" 2> /dev/null
then
  echo "Found a license agreement method; launching TeamSpeak"
elif [ -f "${TS_DIRECTORY}/.ts3server_license_accepted" ] || echo "$*" | grep -q "license_accepted=1" || [ "${TS3SERVER_LICENSE}" = "accept" ]
then
  echo "Found a TeamSpeak 3.13 license agreement method; launching TeamSpeak"
  if [ "${TS_START_COMMAND}" = "./ts3server_minimal_runscript.sh" ]
  then
    echo "INFO: settings in the TeamSpeak 3.13 form are converted on every start; see https://github.com/mbentley/docker-teamspeak#upgrading-to-teamspeak-3150 to switch to the new form"
  fi
else
  echo "Warning: license agreement method hasn't been passed; see the README (https://github.com/mbentley/docker-teamspeak#license-agreement) for how to do so with this Docker image"; echo
fi

# check to see if TS3SERVER_GDPR_SAVE is true
if [ "${TS3SERVER_GDPR_SAVE}" = "true" ]
then
  # overwrite the client_update_stats.sql file to drop the IP
  echo "INFO: Updating 'client_update_stats.sql' to not log client IP addresses for GDPR..."
  echo 'update clients set client_lastconnected=:client_lastconnected:, client_totalconnections=client_totalconnections+1 where client_id=:client_id: and server_id=:server_id:;' > /opt/teamspeak/sql/client_update_stats.sql
fi

export LD_LIBRARY_PATH=".:${LD_LIBRARY_PATH}"
exec "${SU_APP}" teamspeak:teamspeak tini -- "${TS_START_COMMAND}" "$@"
