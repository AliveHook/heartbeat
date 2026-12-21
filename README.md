# AliveHook Heartbeat

[![GitHub Marketplace](https://img.shields.io/badge/Marketplace-AliveHook%20Heartbeat-blue?logo=github)](https://github.com/marketplace/actions/alivehook-heartbeat) [![Test](https://github.com/jmiraglia-hermes/heartbeat/actions/workflows/test.yml/badge.svg)](https://github.com/jmiraglia-hermes/heartbeat/actions/workflows/test.yml)

Get alerted when a **scheduled GitHub Actions workflow fails, runs late, or silently stops running**.

GitHub tells you about failed runs (sometimes), but never about runs that don't happen: schedules in public repos are
disabled after 60 days without activity, runs are delayed or dropped at busy times, and schedules only run from the
default branch. [AliveHook](https://alivehook.com/?ref=github-action) expects a heartbeat on your schedule and alerts you
by email, Slack, Discord, webhook or PagerDuty when it's late or reports a failure.

Free for 20 monitors. No agent, no dependencies: the action is a single `curl`, and it never fails your workflow if
AliveHook is unreachable.

## Quick start (monitor creates itself)

1. [Sign up](https://alivehook.com/auth/sign-up?ref=github-action) and copy your **workspace ping key** from
   Settings → Ping key.
2. Add it as a repository secret named `ALIVEHOOK_PING_KEY`.
3. Add two steps to the job:

```yaml
on:
  schedule:
    - cron: '17 3 * * *'

jobs:
  nightly:
    runs-on: ubuntu-latest
    steps:
      - uses: jmiraglia-hermes/heartbeat@v1
        with:
          ping-key: ${{ secrets.ALIVEHOOK_PING_KEY }}
          signal: start

      - uses: actions/checkout@v5
      - run: ./scripts/nightly.sh

      - uses: jmiraglia-hermes/heartbeat@v1
        if: always()
        with:
          ping-key: ${{ secrets.ALIVEHOOK_PING_KEY }}
          status: ${{ job.status }}
```

On the first run AliveHook creates a monitor named `<repo> / <workflow> / <job>` with the workflow's cron schedule and a
1-hour grace period (GitHub often starts scheduled runs late). From then on you're alerted when a run fails, or when it
doesn't report in on time.

## Using a monitor's ping URL

Prefer to create the monitor yourself? Copy its ping URL into a secret and use `ping-url` instead:

```yaml
      - uses: jmiraglia-hermes/heartbeat@v1
        if: always()
        with:
          ping-url: ${{ secrets.ALIVEHOOK_PING_URL }}
          status: ${{ job.status }}
```

## Inputs

| Input | Default | Description |
| --- | --- | --- |
| `ping-url` | | The monitor's ping URL. Use this **or** `ping-key`. Store it as a secret. |
| `ping-key` | | Workspace ping key; monitors are addressed by `slug`. Store it as a secret. |
| `slug` | `<repo>-<workflow>-<job>` | Monitor slug when using `ping-key`. |
| `status` | | Pass `${{ job.status }}` in an `if: always()` step: `success` reports success, anything else a failure. |
| `signal` | `success` | Used when `status` is empty: `start`, `success`, `fail`, or an exit code `0`–`255`. |
| `create` | `true` | With `ping-key`, create the monitor on its first ping. |
| `schedule` | the triggering cron | Cron schedule for a created monitor (defaults to `github.event.schedule`). |
| `timezone` | `UTC` | Time zone of the schedule. Set it if your workflow uses `timezone:`. |
| `period` | | For created monitors without a cron schedule: how often to expect a ping (`1h`, `1d`). |
| `grace` | `1h` | How late a run may be before you're alerted. |
| `name` | `<repo> / <workflow> / <job>` | Display name for a created monitor. |
| `message` | | Text stored with the ping (up to 10 KB), such as a summary or log tail. A link to the run is always included. |
| `fail-on-error` | `false` | Fail the step if AliveHook can't be reached or rejects the ping. |

Output: `response`, AliveHook's reply (`OK`, `OK (created)`).

## More

- Signals: `start` lets AliveHook measure run duration and show runs that started but never finished.
- Several jobs? Give each job its own steps; the default slug includes the job name.
- Guide: [Monitor GitHub Actions scheduled workflows](https://alivehook.com/guides/github-actions?ref=github-action)
- Docs: [alivehook.com/docs](https://alivehook.com/docs?ref=github-action) · Support: support@alivehook.com

MIT licensed.
