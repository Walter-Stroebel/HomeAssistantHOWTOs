# Stop fighting Recorder/SQLite bloat — just point it at MariaDB

## The problem people think they have

"My `home-assistant_v2.db` keeps growing, my SD card is dying, I need a
custom Recorder-purge integration / a cron job to VACUUM / a rewrite of
my retention YAML."

## The problem they actually have

Home Assistant's Recorder defaults to SQLite. SQLite is fine for a
default — it needs no separate service and works out of the box — but it
is not a database you should run production time-series load against
long-term. It's not that Recorder is broken; it's that nobody told you
the swap-in fix is one config line, because Recorder already supports a
real RDBMS via SQLAlchemy. Point it at MariaDB and Recorder migrates your
existing data automatically, no export/import dance required.

This isn't a guess — the steps below were run against a live HA
container to confirm the migration actually happens and nothing breaks.

*(Drafted by Claude, proofread and corrected by me — see the
[README](README.md#authorship).)*

## What you need

- Home Assistant running in a container (this was tested against the
  official `homeassistant/home-assistant:stable` image).
- Docker + Docker Compose, for MariaDB.

You do **not** need to separately install a MySQL/MariaDB Python driver.
The official Home Assistant image already ships `mysqlclient`
(`MySQLdb`) — this is the most commonly repeated piece of outdated advice
in guides on this topic, and it's simply no longer true.

## 1. Start MariaDB

```yaml
# docker-compose.mariadb.yml
services:
  mariadb:
    image: mariadb:11
    container_name: ha-mariadb
    restart: unless-stopped
    environment:
      MARIADB_ROOT_PASSWORD: changeme_root
      MARIADB_DATABASE: homeassistant
      MARIADB_USER: homeassistant
      MARIADB_PASSWORD: changeme_ha
    ports:
      - "127.0.0.1:3309:3306"
    volumes:
      - ha-mariadb-data:/var/lib/mysql
    command:
      - --character-set-server=utf8mb4
      - --collation-server=utf8mb4_unicode_ci

volumes:
  ha-mariadb-data:
```

Change the two `changeme_*` passwords before you use this for real.
Port `3309` is only because this test box already had other MySQL
containers on `3306`–`3308` — use whatever's free on yours, `3306` is
the normal default.

```
docker compose -f docker-compose.mariadb.yml up -d
```

## 2. Point Recorder at it

In `secrets.yaml`:

```yaml
recorder_db_url: mysql://homeassistant:changeme_ha@127.0.0.1:3309/homeassistant?charset=utf8mb4
```

In `configuration.yaml`:

```yaml
recorder:
  db_url: !secret recorder_db_url
```

If your HA container runs with `--network host` (common for testbeds),
`127.0.0.1` reaches the host directly. If it's on a Docker bridge
network instead, use the MariaDB container's service name or the
Docker-assigned host IP instead of `127.0.0.1`.

## 3. Restart Home Assistant

```
docker restart homeassistant
```

## The gotcha: it will not tell you it worked

This is the one thing every other guide skips, because most of them are
written without actually running it. Recorder's migration from SQLite to
MariaDB is **silent on success** — there is no `Migration complete!` log
line to grep for. If you go looking for one, you'll assume it's stuck or
failed when it isn't.

Verify it directly instead:

```
docker exec ha-mariadb mariadb -u homeassistant -pchangeme_ha \
  -e "SELECT COUNT(*) FROM states; SELECT COUNT(*) FROM events;" homeassistant
```

Non-zero counts matching (roughly) what you had before means the
migration succeeded. Home Assistant's own `home-assistant_v2.db` file
(SQLite) is left in place afterward, untouched — it's simply no longer
read once `db_url` points elsewhere. Once you've confirmed MariaDB is
correct, you can delete it (or keep it as a cold backup).

## What this actually costs you

MariaDB isn't free — it costs roughly +100–150MB resident RAM over
SQLite once running, plus ~150–250MB of disk for the binary itself, plus
one more systemd/container unit to keep alive. On a Raspberry Pi Zero 2 W
or similarly memory-constrained board, that's a real tradeoff worth
thinking about. On anything Pi 4/5-class or bigger (2GB+ RAM), it's
noise, and you get a database engine that can actually be tuned,
queried, and backed up like production infrastructure — instead of hand
-rolled purge jobs fighting the growth of a file that was never meant to
carry this kind of write load long-term.
