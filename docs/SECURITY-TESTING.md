# Security testing

This repository uses [edge-redteam](https://github.com/855princekumar/edge-redteam)
0.2.0, the shared security-testing companion of the ecosystem, in two places:
an attack pack on every change, and an audit gate on every release tag.

## What is tested, and what is not

The agent has **no listening port and no web UI**: it only opens one outbound
connection to a broker. There is nothing on the agent to attack over the
network, so there is no web pack and no OWASP ZAP scan here. The agent's own
defenses (encryption, per-node keys, replay and forgery rejection, stale last
wills, the systemd sandbox) are tested by the unit tests and the end-to-end
jobs in [ci.yml](../.github/workflows/ci.yml); see
[Tests and CI](../README.md#tests-and-ci).

What edge-redteam tests is **the broker setup the README recommends for a
private broker**, the kind listed with `login: true` in `brokers`: every
client must log in and anonymous access is off. The workflow starts a
disposable Mosquitto 2.0.20 on 127.0.0.1 with
[ci/mosquitto-private.conf](../ci/mosquitto-private.conf); its password file is
made at run time by [ci/start-private-broker.sh](../ci/start-private-broker.sh)
with a random throwaway login that is never printed or stored. Then the `mqtt`
pack attacks it. This checks the recommended configuration, **not the agent,
and not any real broker**: nothing points at a real server or the internet.

The end-to-end test in ci.yml keeps its own anonymous local broker on purpose
(it tests the agent's messages, not broker access control).

| Check | Workflow | When | Blocks on |
|---|---|---|---|
| `mqtt` pack (4 attacks) against the recommended private broker | [redteam.yml](../.github/workflows/redteam.yml) | every pull request, push to main, by hand | any failed defense |
| Release audit gate | [release-gate.yml](../.github/workflows/release-gate.yml) | every `v*` tag | a missing `docs/audits/X.Y.Z.md` or one without `Open confirmed findings: 0` |

## CI flow

```mermaid
flowchart LR
  subgraph pr["Pull request or push to main"]
    A[redteam.yml] --> B["Start a disposable Mosquitto<br/>127.0.0.1:1883<br/>ci/mosquitto-private.conf<br/>throwaway login"]
    B --> C["edge-redteam mqtt pack<br/>profile ci/redteam.json"]
    C --> D["report.md in the job summary<br/>report.json as an artifact"]
    C -->|any failed defense| X[Check fails]
  end
  subgraph tag["Tag v*"]
    T[release-gate.yml] --> G{"docs/audits/X.Y.Z.md<br/>Open confirmed findings: 0?"}
    G -->|yes| OK[Gate passes]
    G -->|no| BL[Gate fails]
    R["ci.yml release job<br/>GitHub release"]
  end
  OK -.->|maintainer checks the gate<br/>before trusting the release| R
```

No web surface, so no ZAP step. The gate is its own workflow next to ci.yml's
release job (it does not change ci.yml), so it shows on the tag as a separate
check.

## Results of the local run

Run on 2026-12-28 10:57 UTC with edge-redteam 0.2.0 (local clone, branch
feat/0.2.0), the `mqtt` pack and [ci/redteam.json](../ci/redteam.json) (no
changes to the pack), against Mosquitto 2.0.20 with
`ci/mosquitto-private.conf` on 127.0.0.1, started by
`ci/start-private-broker.sh`.

| Stopped as designed | Known gaps | Failed defenses | Errors | Skipped |
|---|---|---|---|---|
| 4 | 0 | 0 | 0 | 0 |

| ID | Expected | Result | Evidence | Profile reason |
|---|---|---|---|---|
| MQTT-ANON | stopped | stopped | broker refused the anonymous CONNECT (return code 5, not authorized) | none |
| MQTT-TOPIC-INJECTION | stopped | stopped | broker requires auth; topic injection not reachable anonymously | none |
| MQTT-OVERSIZED | gap | stopped | broker requires auth; oversized PUBLISH not reachable anonymously | none |
| MQTT-FLOOD | gap | stopped | no anonymous connection accepted during the flood (50 refused) | none |

For contrast, the same pack against Mosquitto's anonymous config (the kind the
end-to-end test uses, on another local port) gave 1 failed defense
(MQTT-ANON: "broker accepted an anonymous CONNECT (return code 0)") and exit
code 1, so the check does see a broker without a login. MQTT-FLOOD was a gap
there ("all 50 rapid connections accepted, no rate limit seen").

### What these results do not show

- The probes connect **without a login**. Against a broker that requires one,
  the topic, size and flood attacks stop at the login, so they do not measure
  how the broker treats a client that has a valid (or stolen) login. The
  recommended config sets no message size limit and no connection limit; the
  README does not recommend them, and these results do not claim them.
- MQTT-FLOOD counts refused logins. A broker that refuses 50 anonymous
  connections is not rate limiting; it is refusing anonymous access.

## Open findings

None from this run. The two limits above are about what the pack can measure,
not findings in this repository.

## Run it locally

Needs Docker, Python 3.10+ and a clone of edge-redteam (standard library only).

```bash
pip install ./edge-redteam            # or set PYTHONPATH to the clone
bash ci/start-private-broker.sh 18140
edge-redteam run mqtt --target 127.0.0.1:18140 --profile ci/redteam.json \
  --name mqtt-heartbeat-service --out redteam-report
docker rm -f hb-private-broker
```

On Git Bash for Windows, prefix the start command with `MSYS_NO_PATHCONV=1`.

The release gate, for a version you are about to tag:

```bash
edge-redteam audit-gate --version 1.5.0 --dir docs/audits
```

See [docs/audits/README.md](audits/README.md) for what a release audit holds.
