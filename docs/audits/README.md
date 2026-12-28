# Release audits

Every release from now on needs an audit report here before its tag is
accepted: `docs/audits/X.Y.Z.md` (for example `docs/audits/1.5.0.md` for the
tag `v1.5.0`), containing this exact line:

```
Open confirmed findings: 0
```

The `audit-gate` job in [ci.yml](../../.github/workflows/ci.yml) runs
edge-redteam's shared release audit gate on every `v*` tag and fails when the
file is missing or the line is not there. The `release` job needs it, so no
GitHub release is published without the report. The same check runs locally:

```bash
python -m edge_redteam audit-gate --version 1.5.0 --dir docs/audits
```

What a report should hold: the version and date, the edge-redteam version and
the result counts of the red team run (see
[../SECURITY-TESTING.md](../SECURITY-TESTING.md)), the CI results for the
release commit, any finding with its fix or the reason it is accepted, and the
line above. Earlier releases (up to 1.4.0) were made before this gate and have
no report here; none is written after the fact.
