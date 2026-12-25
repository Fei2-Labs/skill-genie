# crewbot-handoff

Carry a KiroCrew Bot's unfinished work across a Fresh start.

## What it does

A Fresh start clears the Bot's conversation but keeps its work ledger, notes, workers and schedules. Before it, this skill saves what exists only in the conversation. Afterwards it compares what was saved with the live state and continues without doing or handing out the same work twice.

## When to use

- Before a Fresh start: ask the Bot to hand off with `crewbot-handoff` (`Bot 交接`)
- After a Fresh start: ask it to take over with `crewbot-handoff` (`Bot 接手`)

Every KiroCrew Bot can use it in its own chat. A Bot with a work ledger saves tasks there and the rest in its notes. A Bot without one keeps everything in its notes, which hold 4,000 characters. Each Bot has its own notes and ledger, so Bots that share a folder do not overwrite each other.

## Why not `session-handoff`

`session-handoff` writes a file. Some Bots have no file tools, and Bots that share a folder would overwrite each other's file. A Bot's notes are shown to it automatically in every new conversation.

## Install

Copy the folder; do not link it. KiroCrew does not load a skill through a link that points outside its skill folders:

```bash
cp -R skills/crewbot-handoff ~/.kiro/skills/
```

Copy it again after an update. This skill was first published as `ceo-handoff`; remove that copy if you have it.

---

**Source**: [github.com/Fei2-Labs/skill-genie](https://github.com/Fei2-Labs/skill-genie)
**Author**: [@clarezoe](https://x.com/clarezoe)
