# AI Memory Index

Curated, Git-tracked project memory for agents and developers working on `ai-devbox`. It captures durable knowledge that should survive a session; it is not a chat log.

## Read this first

1. [architecture.md](architecture.md) — components, mounts, and data flow.
2. [conventions.md](conventions.md) — naming, paths, and documentation rules.
3. [pitfalls.md](pitfalls.md) — things that have already gone wrong.
4. [decisions/](decisions/) — why the design is the way it is.

## How to use it

- Read the relevant documents before editing or reviewing; a small change does not need all of them.
- When a change alters behavior, paths, or a decision, update the matching memory document in the same change. Add a file in `decisions/` for choices that are hard to reverse.
- Keep entries short, factual, and linked to the code or README section they describe.
- If memory and code disagree, the code and README win; fix the memory.

## What does not belong here

- Credentials, tokens, API keys, or `.dsh/.credentials.yaml` contents.
- Session transcripts, raw tool output, or full prompts.
- Machine-specific paths or hostnames.
- Generated caches, logs, or environment dumps.

DSH runtime state lives in the `ai-devbox-dsh-state` Docker volume (mounted at `/state`; `~/.dsh` is a symlink to `/state/.dsh`) and must not be committed or shared as a volume. For collaboration, share reviewed docs and handoffs instead.

## Handoffs

When pausing work for another developer, leave a short note in the change description, PR, or issue with: what changed, current state, open questions, and next steps. Do not paste raw transcripts.

## Maintaining this repository with DSH

Use the separate-clone workflow in the README ("Working on `ai-devbox` with DSH"): the main checkout is not mounted in the `dsh` container; attach the clone under `/home/vscode/projects`, use it as the DSH workspace, and let DSH commit there; sync the commits into the main checkout on the host.
