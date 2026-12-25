# ceo-handoff

Carry a KiroCrew `ceo` Bot's unfinished work across a Fresh start.

## What it does

A Fresh start clears the Bot's conversation but keeps its work ledger, notes, workers and schedules. Before it, this skill saves what exists only in the conversation into the ledger and the notes. Afterwards it compares both with the live state and continues without handing out the same work twice.

## When to use

- Before a Fresh start: ask the Bot to hand off with `ceo-handoff` (`CEO 交接`)
- After a Fresh start: ask it to take over with `ceo-handoff` (`CEO 接手`)

Only the KiroCrew Bot whose short name is `ceo` runs it. Any other Bot stops without changing anything.

## Why not `session-handoff`

A KiroCrew Bot that hands tasks to other Bots has no file or shell tools, so it cannot write a handoff file. This skill uses `work_ledger_record` and `save_notes` instead.

## Install

Copy the folder; do not link it. KiroCrew does not load a skill through a link that points outside its skill folders:

```bash
cp -R skills/ceo-handoff ~/.kiro/skills/
```

Copy it again after an update.

---

**Source**: [github.com/Fei2-Labs/skill-genie](https://github.com/Fei2-Labs/skill-genie)
**Author**: [@clarezoe](https://x.com/clarezoe)
