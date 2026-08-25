# Home Assistant HOWTOs

Short, verified writeups for Home Assistant problems that get talked about
a lot and solved badly — usually because the "solution" people reach for
is more work than the one that's already built in.

Every HOWTO here was actually run against a live Home Assistant instance
before being written down. No copy-pasted advice, no "should work."

## Authorship

These writeups are drafted by Claude (Anthropic), working alongside me
against a real testbed, and proofread/corrected by me before anything
gets committed. Where it's relevant to the story itself (see
[HOWTO-rrdtool.md](HOWTO-rrdtool.md)), the AI's own wrong turns are
described honestly rather than edited out.

## HOWTOs

- [**Stop fighting Recorder/SQLite bloat — just point it at MariaDB**](HOWTO-useMariadb.md).
  Home Assistant's database keeps growing, people write custom purge
  integrations and hand-tune retention YAML to fight it, and the actual
  fix is one `db_url` line — Recorder migrates the data for you.

- [**Your dashboard is lying to you — a real overnight investigation, warts and all**](HOWTO-rrdtool.md).
  An "impossible" sensor dip on a fresh Lovelace dashboard turned into
  three separate real bugs: HA's history-graph card fabricating zero
  from a restart-induced dropout, a years-old sanitizer inconsistency
  in an existing app, and RRDtool's own interpolation artifact — plus
  two years of real backfilled data to show what honest long-range
  sensor graphs actually look like once those are fixed.

More to come as they turn up.

## License

MIT — see [LICENSE](LICENSE).
