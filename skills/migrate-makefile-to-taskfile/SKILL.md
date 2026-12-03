# Skill: migrate-makefile-to-taskfile

Convert a `Makefile` into an equivalent `Taskfile.yaml` (for [go-task/task](https://taskfile.dev)). Stack-agnostic — works on any Makefile (PHP, Python, Node, Docker/infra, etc.), not just PrestaShop projects.

The skill produces an **idiomatic** Task file: where a Make pattern has a native Task equivalent (idempotency checks, confirmations, required vars, file-staleness), it uses that equivalent rather than transliterating the underlying shell literally. It never deletes or edits the original Makefile — migration is additive, and removal is left to the user once they've verified the result.

## Trigger

User types `/migrate-makefile-to-taskfile` or asks to "migrate", "convert", or "port" a Makefile to a Taskfile / Task / go-task.

## Step 1 — Locate the Makefile(s) in scope

1. If the user named a path, use it. Otherwise search the project:
   ```bash
   find . -maxdepth 4 -iname "Makefile*" -not -path "*/node_modules/*" -not -path "*/vendor/*"
   ```
2. If there's exactly one, confirm it with the user and proceed.
3. If there are several (monorepo / multi-module layout), list them and ask the user which one(s) are in scope for this run. Don't assume "all of them."
4. If more than one Makefile is in scope, ask whether the output should be:
   - **One `Taskfile.yaml` colocated next to each Makefile** (default — mirrors Make's own layout, safest, no cross-file coupling), or
   - **A single root Taskfile using `includes:`** to pull in a namespaced Taskfile per subdirectory (e.g. `module-a:build`). Only do this if the user explicitly asks for consolidation.
5. Check whether a `Taskfile.yml` or `Taskfile.yaml` already exists at (or near) the target location.
   - If yes, read it fully first and match its existing conventions (task naming style, whether it uses `aliases:`, `set:` flags, `dir:` pattern, etc.) instead of the defaults below — an existing file's conventions always win over this skill's defaults.
   - If no, use the defaults in Step 5. Check the project's `CLAUDE.md`/global `Context.md` for a file-name preference (the user's global `Context.md` says `Taskfile.yml`).

## Step 2 — Parse the Makefile

Read the whole file and identify, before writing anything:

- **Variables**: `VAR = value`, `VAR := value`, `VAR ?= value`, and dynamic ones (`` VAR := $(shell cmd) ``)
- **Conditionals**: `ifeq`/`ifneq`/`ifdef` blocks (commonly OS detection or "is docker running" checks)
- **`.PHONY` list**, `.DEFAULT_GOAL`, `.ONESHELL`, `export VAR` lines
- **Help mechanism**: a `help:` target that greps `##` comments (very common) — this gets replaced, not translated
- **Comment banners** used as visual section dividers (e.g. `## —— Docker 🐳 ——` or `# ─── Setup ───`) — these become task-name namespaces
- **Each target**: name, `## doc comment` if present, prerequisites (`target: dep1 dep2`), recipe lines, whether any recipe line does a required-var guard (`if [ -z "$(VAR)" ]; then ... exit 1; fi`), an idempotency check (`if [ -f x ]; then skip`), or an interactive confirm (`read -p`, or a `sleep N` used as an abort window)
- **Real file targets** (rare in dev-tooling Makefiles, common in build-artifact Makefiles): a target whose name is an actual output file with real file prerequisites, relying on mtime staleness — distinct from `.PHONY` targets that always run

Flag anything that doesn't map cleanly for manual review at the end (see Step 7): recursive `$(MAKE) -C dir`, pattern rules (`%.o: %.c`), `$(wildcard …)`/`$(patsubst …)`/`$(foreach …)`, order-only prerequisites (`target: normal | order-only`), multi-target rules, `.SECONDARY`/`.INTERMEDIATE`.

## Step 3 — Derive a proposed name and classification per target

For every target found in Step 2, compute a *proposed* (not final) name and classification. These are defaults for the user to confirm or override in Step 4 — never commit to them silently.

**Proposed name** — apply the namespace heuristic:
- Group targets by the comment banner they fall under (if any), and turn the banner into a colon-namespace prefix for every task in that group, e.g. targets under `## —— Docker 🐳 ——` → `docker:build`, `docker:up`, `docker:down`.
- If a target's own name already contains a natural namespace separator (`docker-build`, `test-integration`) and there's no banner, convert the first hyphen-delimited segment into the namespace: `docker-build` → `docker:build`, `test-integration` → `test:integration`.
- Otherwise propose the target's own name, kebab-cased.
- Propose the short/un-namespaced form as an `aliases:` entry when it reads naturally on its own (e.g. task `stack:build` with `aliases: ['build']`).

**Proposed classification** — pick exactly one of `public` / `internal` / `skip`:
- Default to **public** (listed in `task --list-all`, directly callable).
- Default to **internal** only when the target is *never* referenced anywhere except as another target's prerequisite (never called from CI, docs, README, scripts, or typed as a likely entry point) — mirrors Task's `internal: true`.
- Never default a target to **skip** on the skill's own judgement — that bucket exists for the user to choose. The one exception is a target that only wraps a tool whose own Makefile or tooling already provides it (e.g. the PrestaShop project's own Makefile): propose `skip` with that reason, and still confirm it in Step 4.
- Tasks the user asks for that have no Makefile target (additions, e.g. a helper for ngrok or opening a container shell) are not part of the inventory. Add them in Step 6 when the user asks, and list them under "Additions" in Step 8. Instead, when a target looks like a candidate for skipping (no `##` doc comment, name suggests it's dead/legacy/temporary, e.g. `old-*`, `tmp-*`, `deprecated-*`, or it's already unreferenced and looks abandoned), surface it in the Notes column of the Step 4 table so the user can decide.

## Step 4 — Present the inventory table and collect corrections

Before generating anything, show the user **one table** covering every target discovered in Step 2, using the proposals from Step 3:

| Make target | Proposed Task name | Proposed class | Notes |
|---|---|---|---|
| `docker-build` | `docker:build` | public | — |
| `_check-env` | `check:env` | internal | only ever used as a prerequisite of `install` |
| `old-deploy` | `deploy:old` | public | name suggests legacy/unused — consider `skip`? |

Then ask the user to reply with corrections only (they don't need to confirm every row individually) — e.g. "skip old-deploy, rename docker:build to build, make test:unit public not internal." Treat silence on a row as acceptance of its proposal. Do not proceed to Step 5 until the user has had a chance to respond to the table.

If the user defers part of the table ("we'll see later for the assets"), keep those rows at their proposed names, mark them as "to revisit" in the Step 8 report, and migrate the rest.

If the user wants to review a large Makefile section-by-section instead of all at once, or wants every single target confirmed individually, follow that instead — the table is the default flow, not a rigid requirement.

Once confirmed, `skip` targets are dropped entirely (not migrated, not mentioned again except in the Step 8 report), `internal` targets get `internal: true` in the generated Taskfile, and `public` targets are listed normally.

## Step 5 — Mapping rules (Make → Task)

Apply these conversions to every target that wasn't `skip`ped in Step 4. Defaults shown are used only when no existing Taskfile convention overrides them (Step 1.5).

| Make construct | Task equivalent |
|---|---|
| `TARGET: ## comment` | Task name (as confirmed in Step 4) + `desc: 'comment'` |
| Target with no `##` comment | Still write a short `desc:` for every public task. `task --list` only shows tasks that have a `desc:`, so a bare task is invisible in the default listing. Write descriptions from what the recipe does, and list them in the Step 8 report so the user can correct them |
| Renamed target (e.g. `start-test` → `docker:up:e2e`) | Keep the old Make name as an alias on the new task: `aliases: [ 'start-test' ]`. Existing muscle memory, docs and scripts keep working |
| Make's first target when no `.DEFAULT_GOAL` is set (Make runs it on a bare `make`) | Do **not** turn it into the `default:` task. Always give `default:` the task listing: `cmd: task --list-all --sort alphanumeric` (no `${TASKFILE}` — under `set: nounset` an unset shell variable aborts the task). Report the change in Step 8, since a bare `make` and a bare `task` now behave differently |
| Several commands in one recipe | Use `cmd: \|` for a multi-line shell block. Use `cmd: '…'` for one line. Use `cmds:` only for a mix of `task:` chains and `cmd:` steps |
| Recipe lines that `cd` into a directory | Each Make recipe line runs in its own shell, so `cd` does not carry over. A Task `cmd: \|` block shares one shell, so wrap each `cd` line in a subshell: `(cd dir && npm run x)`. Otherwise a later line runs in the wrong directory |
| Container-run tasks (`docker compose run/up/down`) | Compose variants in a `vars:` entry (e.g. `COMPOSE_TEST: docker compose -f a.yml -f b.yml`), referenced as `{{.COMPOSE_TEST}}` |
| `.PHONY: x` | Drop — Task tasks always run unless they declare `sources:`/`generates:` |
| `.DEFAULT_GOAL := help` | Root `default:` task with `cmd: task --list-all --sort alphanumeric` |
| `.DEFAULT_GOAL := <real target>` (or first target, no `.DEFAULT_GOAL`) | `default:` still lists the tasks (see the row above). Don't make it run the target. Record the difference in Step 8 |
| `help:` target parsing `##` comments via grep/awk | Delete entirely. Task's built-in `--list-all` + per-task `desc:` replaces it |
| Static variable `VAR := value` used in ≥2 targets | Top-level `vars: { VAR: value }`, referenced as `{{.VAR}}` |
| Variable used in exactly one target | Fine to keep as a local shell variable inside that task's `cmd: \|` block instead of promoting it |
| Dynamic variable `` VAR := $(shell cmd) `` | `vars: { VAR: { sh: cmd } }` |
| `ifeq`/`ifneq` branching (OS detection, "is X running" checks) | Push the branch into the shell script inside `cmd: \|` as a plain bash `if`/`else`. Don't attempt this with Go template `{{if}}` — this repo family's existing Taskfiles always keep branching in shell, not in templating |
| `target: dep1 dep2` (prerequisite chain) | Sequential `cmds: [{task: 'dep1'}, {task: 'dep2'}]` — **not** `deps:`. Task's `deps:` run concurrently, which silently breaks Make's ordering guarantee. Only use `deps:` if the prerequisites are genuinely order-independent and you can justify that in the migration notes |
| Multi-line recipe (several commands under one target) | Join into a single `cmd: \|` block preserving order |
| `@` prefix silencing echo | No action needed — Task doesn't echo by default. Note: if the target Taskfile sets `set: [..., xtrace]` at the top level (this repo family's convention), every command is echoed regardless of `@`; call this out to the user if a target's output was meant to be silent |
| Required-var guard with a custom usage message (`if [ -z "$(VAR)" ]; then echo "Usage: ..."; exit 1; fi`) | `preconditions: [{sh: 'test -n "{{.VAR}}"', msg: 'Usage: task <name> VAR=value'}]` — preserves the custom message |
| Required-var guard with no custom message | `requires: { vars: [VAR] }` |
| Idempotency check (`if [ -f x ]; then skip; else ...; fi`, or a `docker ps` check before starting a service) | Task's native `status:` — e.g. `status: ['test -f x']` or `status: ['test -n "$(docker compose ps --quiet svc)"']`. The whole `cmds:` block is skipped (and reported as skipped) when any status check succeeds |
| Interactive confirm (`read -p "Type yes"`) or a `sleep N` used as an abort window before a destructive action | Task's native `prompt: 'question text'` on the task — blocks with a real confirmation instead of a countdown. This is a deliberate UX upgrade per the idiomatic-mapping choice; note it in the migration summary since the interaction changes |
| `make target VAR=value` CLI override | `task target VAR=value`, same name, referenced as `{{.VAR}}` in the task. Preserves Make's exact invocation ergonomics |
| Optional var with a default (`VAR ?= default` or `$(if $(VAR),$(VAR),default)`) | `{{.VAR | default "default"}}` in the template, or a top-level `vars:` entry with that default |
| Real file target with file prerequisites (mtime staleness, e.g. `dist/bundle.js: src/*.js`) | `sources:` (glob of prerequisite files) + `generates:` (the output file) on the task, so Task skips the rebuild when nothing changed, same as Make |
| `export VAR` | Task `env:` block, at task level or root level depending on how widely it's needed |
| Recursive `$(MAKE) -C dir target` | `includes: { dir: './dir/Taskfile.yaml' }` at the root, called as `dir:target` — only if that subdirectory is also being migrated in this run; otherwise flag for manual review |
| Every generated task | `dir: '{{.TASKFILE_DIR}}'` unless the recipe explicitly needs a different working directory |

Top of every generated/updated file (unless an existing file already sets these differently — then match the existing file):
```yaml
version: '3'
set: [ 'errexit', 'nounset', 'pipefail', 'xtrace' ]
```

## Step 6 — Generate the Taskfile

1. Write the full `Taskfile.yml` with the Write tool (or Edit if merging into an existing file), using exactly the names and classifications confirmed in Step 4.
2. Order tasks **by behaviour**, not alphabetically. The file should read in the order a developer uses the project. Use these groups, in this order, skipping any group that has no tasks:
   1. **Listing:** `default:` (always `task --list-all --sort alphanumeric`)
   2. **Lifecycle:** `install`, `start`, `stop`, in the order a developer runs them
   3. **Containers:** `docker:pull`, `docker:build`, `docker:up`, `docker:down`
   4. **Database:** e.g. `db:wait`
   5. **Hosts:** e.g. `hosts:update`, `hosts:info`
   6. **SSL:** e.g. `ssl:generate`, then its helpers
   7. **Assets:** build, debug, watch variants first, then their helpers
   8. **Emails:** build tasks, then their helpers
   9. **Git hook:** e.g. `git:hook`
   10. **Testing and checks:** E2E containers (`docker:up:e2e`, `docker:down:e2e`), Playwright tasks, static checks or scanners
   11. **Misc:** one-off project tools (e.g. `permissions`)
   12. **Additions:** tasks with no Makefile target (see Step 5, "Additions")

   Within a group, list the public tasks first, then the `internal: true` helpers they call. Put a helper right after its group, not at the top of the file.

   The group names above are a reference order taken from the `ma-deco` migration. Keep the sequence, and rename or drop groups to fit the project. Don't sort the file alphabetically, and don't reorder by the Makefile's line order without checking the behaviour. The `--sort alphanumeric` flag in `default:` only sorts the *listing output*; it doesn't dictate the file order.
3. Set `internal: true` on every task classified `internal` in Step 4. Leave `public` tasks unmarked (listed normally). `skip`ped targets are simply absent from the file.

## Step 7 — Validate

1. Confirm `task` is installed (`task --version`); if not, tell the user to install it and pause.
2. Run `task --list-all --taskfile <generated-file>` to confirm the file parses and every `public` task is listed with a sensible name/description.
3. Do **not** execute tasks that have side effects (docker up/down, deploys, deletions) as part of validation — listing/parsing is sufficient. If the user wants a live smoke test, ask which specific read-only task (e.g. a `--dry` or `status`-only one) is safe to actually run.

## Step 8 — Report

Give the user:
- A table of Make target → Task task name → final classification (public/internal/skip), reflecting what was actually confirmed in Step 4, not the original proposal.
- **Additions**: tasks the user asked for that have no Makefile target (e.g. `ngrok:*`, `exec:cli`). List them separately from the migrated targets, and mark them as mandatory if the user says so.
- **Skipped**: targets dropped in Step 4, with the reason the user gave (e.g. "duplicates the PrestaShop Makefile").
- The `default:` behaviour change (listing instead of running the first target), if it applies.
- Anything flagged in Step 2 as not mapping cleanly (recursive make, pattern rules, GNU Make functions, order-only prerequisites) with a note on how it was handled or that it needs manual attention.
- Any place where behavior was intentionally upgraded rather than literally preserved (`prompt:` replacing a `sleep`/`read -p`, `status:` replacing a manual file check) so the user can sanity-check the UX change.
- An explicit reminder that the original Makefile was left untouched — deleting it is a manual step once they've verified the migration.
