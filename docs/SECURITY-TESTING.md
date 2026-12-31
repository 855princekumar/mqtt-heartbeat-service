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
with a random throwaway login that is never printed or stored. The script hands
that login to the pack (`EDGE_REDTEAM_MQTT_USERNAME` and
`EDGE_REDTEAM_MQTT_PASSWORD` through `$GITHUB_ENV`, the password masked in the
log), so the topic, size and flood checks run as a logged-in client;
MQTT-ANON still connects without a login. Then the `mqtt` pack attacks it. This checks the recommended configuration, **not the agent,
and not any real broker**: nothing points at a real server or the internet.

The end-to-end test in ci.yml keeps its own anonymous local broker on purpose
(it tests the agent's messages, not broker access control).

| Check | Workflow | When | Blocks on |
|---|---|---|---|
| `mqtt` pack (4 attacks) against the recommended private broker | [redteam.yml](../.github/workflows/redteam.yml) | every pull request, push to main, by hand | any failed defense |
| Release audit gate | `audit-gate` job in [ci.yml](../.github/workflows/ci.yml) | every `v*` tag; the `release` job needs it | a missing `docs/audits/X.Y.Z.md` or one without `Open confirmed findings: 0` |

## CI flow

```mermaid
flowchart LR
  subgraph pr["Pull request or push to main"]
    A[redteam.yml] --> B["Start a disposable Mosquitto<br/>127.0.0.1:1883<br/>ci/mosquitto-private.conf<br/>throwaway login to the pack"]
    B --> C["edge-redteam mqtt pack<br/>profile ci/redteam.json"]
    C --> D["report.md in the job summary<br/>report.json as an artifact"]
    C -->|any failed defense| X[Check fails]
  end
  subgraph tag["Tag v* (ci.yml)"]
    T["tests, broker, install,<br/>join, bulk, scans"] --> R
    G{"audit-gate:<br/>docs/audits/X.Y.Z.md<br/>Open confirmed findings: 0?"}
    G -->|yes| R["release job<br/>GitHub release"]
    G -->|no| BL[No release published]
  end
```

No web surface, so no ZAP step. The `release` job in ci.yml needs the
`audit-gate` job as well as every test job, so a tag without its audit report
publishes nothing.

## Results of the local run

Run on 2026-12-28 11:11 UTC with edge-redteam 0.2.0 (local clone, branch
feat/0.2.0, commit 7a7a2d9), the `mqtt` pack and
[ci/redteam.json](../ci/redteam.json) (no changes to the pack), against
Mosquitto 2.0.20 with `ci/mosquitto-private.conf` on 127.0.0.1, started by
`ci/start-private-broker.sh`, with a throwaway login given to the pack.

| Stopped as designed | Known gaps | Failed defenses | Errors | Skipped |
|---|---|---|---|---|
| 2 | 2 | 0 | 0 | 0 |

| ID | Expected | Result | Evidence | Profile reason |
|---|---|---|---|---|
| MQTT-ANON | stopped | stopped | broker refused the anonymous CONNECT (return code 5, not authorized) | none |
| MQTT-TOPIC-INJECTION | stopped | stopped | broker closed the connection on a wildcard PUBLISH topic (logged-in client) | none |
| MQTT-OVERSIZED | gap | gap | broker accepted a 1048576 byte payload and still answered a ping | none (the pack declares it a gap) |
| MQTT-FLOOD | gap | gap | all 50 rapid logged-in connections accepted, no rate limit seen | none (the pack declares it a gap) |

The two gaps are real and expected: `ci/mosquitto-private.conf` follows the
README, which recommends a login and no anonymous access but says nothing
about a message size limit or a connection limit. A client that has a valid
login (or a stolen node login) can publish a 1 MB message and open many
connections quickly. The pack marks both attacks as `gap` by design, so they
are reported in every run without failing CI.

For contrast, the same pack against Mosquitto's anonymous config (the kind the
end-to-end test in ci.yml uses, on another local port, no login given) gave
1 stopped, 2 gaps, 1 failed defense and exit code 1: MQTT-ANON failed with
"broker accepted an anonymous CONNECT (return code 0)". So the check does see
a broker without a login.

### Possible hardening (not applied)

The broker config is kept as the README recommends. Operators who want to
close the two gaps on their own private broker can add Mosquitto options such
as `message_size_limit` (or `max_packet_size`), `max_connections` and
per-listener limits, sized for the fleet (one heartbeat is about 120 bytes; one
connection per node). If the README starts recommending them, add them to
`ci/mosquitto-private.conf` and the two attacks should then show `stopped`.

## Open findings

None. No attack produced a failed defense. The two gaps above are the pack's
declared gaps for a broker without size or connection limits, listed so they
stay visible.

## Run it locally

Needs Docker, Python 3.10+ and a clone of edge-redteam (standard library only).

```bash
pip install ./edge-redteam            # or set PYTHONPATH to the clone
export EDGE_REDTEAM_MQTT_USERNAME=rt
export EDGE_REDTEAM_MQTT_PASSWORD="$(python3 -c 'import secrets; print(secrets.token_hex(16))')"
bash ci/start-private-broker.sh 18140   # uses the login exported above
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

## The agent as a TLS client (edge-redteam 0.3.0)

The agent connects out to public brokers over TLS, so the question that matters is whether it
would talk to a broker it should not trust. edge-redteam's `tls` pack plays the broker on
127.0.0.1 with test certificates; `ci/tls_client.py` connects with the agent's own settings
(`heartbeat_agent.tls_context`: the system CA store, the certificate and host name verified,
TLS 1.2 or newer). Each attack first checks that the agent accepts a certificate it should
(the control), then that it refuses a bad one.

| Attack | Result (local run, 1 January 2027) | Why it was refused |
| --- | --- | --- |
| TLS-SELF-SIGNED | stopped | unknown certificate authority |
| TLS-EXPIRED | stopped | certificate expired |
| TLS-WRONG-HOST | stopped | certificate for another host name |

It runs in `redteam.yml` (`tls-pack`) on every pull request and push to main.
