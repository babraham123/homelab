# Apply notes: `notes/apply.md`

The list of what is committed but not yet on the nodes, and of checks still owed. The human
applies it, alone or with `/apply` ([guide](../guides/claude_apply.md)); agents only write it.
`notes/` is gitignored and exists only in the main checkout. A session in a worktree can't write
there: it ends its reply with the section, ready for a main-checkout session to add.

## When to write it

- After committing a change that a node has to receive: add or extend that change's section in
  the same turn
- After a deploy or check the human reports done: record it (below)
- Never as a log: a line that describes something finished and owed nothing is deleted

## Layout

```markdown
# Apply to the servers

## State

- Dated facts a reader needs before starting: what is deployed through which commit, what is off

## Short title of the change (commits, ticket)

One or two sentences: what changes on the node and what the human will notice. Preconditions
(pve2 on, from the LAN, a quiet evening) and the way back if it goes wrong.

    # From the laptop, main checkout at COMMIT or later
    tools/deploy_src.sh secsvcs
    ssh -t manualadmin@secsvcs 'sudo image_updater --dry-run'   # → nothing blocked
    ssh autoadmin@secsvcs install_vmalert                       # → active

- Check: what to look at off the terminal, and the result that passes
- Claude check: a metric or log query Claude runs afterwards, and the result that passes
```

- **One section per change**, in the order to apply them. Sections that wait on hardware,
  another person or a date go last, and their first line says what they wait on.
- **Fenced commands are steps**, one per line, each under a `# From ...` / `# On ...` comment
  that says where it runs. A trailing `# → ...` states the expected result. A command over
  about 70 characters is split with `\`.
- **Root on a node** is `ssh -t manualadmin@NODE 'sudo ...'`; nothing logs in as root.
- **The scan gate goes first**: a section that installs or updates a container runs
  `sudo image_updater --dry-run` on that node straight after the deploy, so every blocked image
  is known and decided before the installs. An accept is the human's call and is never written
  as a step: write `# blocked → decide with Claude`.
- **Checks say who makes them**: `Check:` for the human, `Claude check:` for a query.
- A step from a guide is written out here, not referenced, unless it is long and the guide
  section is named exactly.

## Recording results

- A step that passed is deleted. A section whose last step and check passed is deleted, and
  `## State` gains a line only if a later section depends on it.
- A step that failed or was skipped stays, with a comment under it:
  `# FAILED 2026-12-18: upload stopped, vpnsvcs didn't resolve` or `# SKIPPED 2026-12-20: VM off`
- A check that can't be made yet stays with its date: `Claude check, after Sat 2026-12-26 02:00:`
