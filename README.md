# Home Assistant HOWTOs

Short, verified writeups for Home Assistant problems that get talked about
a lot and solved badly — usually because the "solution" people reach for
is more work than the one that's already built in.

Every HOWTO here was actually run against a live Home Assistant instance
before being written down. No copy-pasted advice, no "should work."

## HOWTOs

- [**Stop fighting Recorder/SQLite bloat — just point it at MariaDB**](HOWTO-useMariadb.md).
  Home Assistant's database keeps growing, people write custom purge
  integrations and hand-tune retention YAML to fight it, and the actual
  fix is one `db_url` line — Recorder migrates the data for you.

More to come as they turn up.

## License

MIT — see [LICENSE](LICENSE).
