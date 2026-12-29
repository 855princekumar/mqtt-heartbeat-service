# Changelog

## Unreleased

- CI: edge-redteam 0.2.0 `mqtt` pack (`redteam.yml`) against a disposable
  Mosquitto set up as recommended for a private broker
  (`ci/mosquitto-private.conf`, login required, throwaway login made at run
  time and given to the pack, so its checks run past the login). Local run:
  2 stopped, 2 known gaps (no message size limit, no connection rate limit),
  0 failed. It tests the broker setup, not the agent (no listening port).
- CI: release audit gate in `ci.yml` on `v*` tags; the GitHub release job
  needs it, so a release needs `docs/audits/X.Y.Z.md` with
  `Open confirmed findings: 0`.
- Docs: `docs/SECURITY-TESTING.md`, `docs/audits/README.md`.

## 1.4.0 (2026-12-12)

- IPv4 first when resolving a broker (as in the agent EdgeShell ships since
  1.3.1): a site whose router gave out an IPv6 route that led nowhere made every
  connection wait out each IPv6 address, so setup ran out of time.
- `brokers` in `config.yaml`: up to 8 brokers tried in order, one at a time.
  Each has its own way in, port, WebSocket path, ports and `login`. The first
  that works carries the heartbeat; the agent stays on it and starts again from
  the first broker at every new 10-minute topic window and after three beats
  without a connection. A refused login moves on to the next broker.
- The `mqtt.env` login goes only to brokers with `login: true`, also in
  `setup.py --test` and `--set-credentials`.
- Logs and `setup.py --test` name the broker that carries the heartbeat.
- `setup.py --merge-config` writes the `brokers` list when the pushed file has
  one and removes it when it has none.
- Without `brokers` the agent works exactly as 1.3.0.
