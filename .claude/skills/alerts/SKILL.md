---
name: alerts
description: Investigate every homelab alert that fired in a time window and report each one's cause. Use when asked to investigate, check or explain alerts, or what fired over the past hours or days.
---

# /alerts [WINDOW]

`$ARGUMENTS` is the window, such as "6 hrs" or "2 days"; with none, the past 24 hours. The
queries run through the VictoriaMetrics and VictoriaLogs MCP tools; `docs/queries.md` has their
calling rules, the label names and the query starting points.

## 1. List what fired

Turn the window into an absolute UTC start time. Then, with the window as a duration `W`:

```promql
sum by (alertname, severity, host, hostname, service, step) (
  count_over_time(ALERTS{alertstate="firing"}[W])
)
```

Each series is one alert instance, and its value is the number of evaluations it was firing for.
Add the metrics tool `alerts` for what is firing or pending right now. The step is done when
every instance is in a list with its first and last firing time (`query_range` on its `ALERTS`
series).

## 2. Find each cause

For every instance in the list:

1. Read its rule in `src/services/vmalert/configs/`: the expression, the `for` and the comment
   above it, which often records why the rule is shaped as it is.
2. Graph the expression's own series across the window, so you see the value that crossed the
   threshold and when.
3. Read the logs of the service or node it names, from ten minutes before the first firing.
4. Settle it as one of:
   - **fault**: something broke, and the logs or metrics say what
   - **expected**: the state is known and intended, such as pve2 and everything on it being off
   - **rule**: the expression fires on a state that isn't a problem, or keeps firing after it ended

An instance is settled when you can quote the log line or the metric value that shows its cause.
One you can't settle is reported as open, with what you checked.

## 3. Report

One table, most severe first: alert and instance, when it fired, verdict, the evidence, and the
fix you propose (a repo change, a command for `notes/apply.md`, or nothing). Group instances that
share a cause into one row. Under the table, list alerts that are still firing and anything that
should have fired in the window and didn't.

Propose fixes; make them when the human picks which.
