# Skill: index-prestashop-project

Scan an entire PrestaShop project (stack, PrestaShop specifics, custom code, environments, working conventions) and write the findings to `.claude/CONTEXT.md` — a single top-level file that gives an AI agent enough context to work in the repo without re-discovering the basics every session.

It also specifically detects whether the project is orchestrated with **Task** (`Taskfile.yml`/`Taskfile.yaml`, go-task) and, when a Taskfile wraps `docker compose exec` / `docker exec` in its own tasks, records a working-convention rule in `CONTEXT.md` to always prefer those Task commands over calling Docker directly.

This skill only produces the project-level index. Per-module deep dives (`.claude/modules/<name>/CONTEXT.md`) are the `index-prestashop-module` skill's job, and business-unit grouping (`.claude/business-unit/`) is `index-business-units`' job — this skill offers to hand off to the latter at the end.

## Trigger

User types `/index-prestashop-project` or asks to "index this project", "generate CONTEXT.md", "onboard AI context for this repo", or similar for an *existing* PrestaShop codebase (as opposed to `onboard-prestashop-project`, which scaffolds a brand new one).

---

## Step 1 — Discover the base project structure

Run in parallel:

```bash
find . -maxdepth 1 -not -path . | sort
```
```bash
ls modules/ 2>/dev/null
```
```bash
ls themes/ 2>/dev/null
```
```bash
ls -d admin* bo-* backoffice* 2>/dev/null
```
```bash
cat composer.json 2>/dev/null
```
```bash
find . -maxdepth 2 -iname "Version.php" -path "*Core*" 2>/dev/null
```
```bash
ls translations/ 2>/dev/null
```

Also read `README.md` if it exists, and any existing `.claude/CONTEXT.md` (needed for Step 8's merge decision).

From this, determine: PrestaShop version, whether it's a full source checkout or a composer-managed skeleton, the renamed admin folder (if any), and available locales.

---

## Step 2 — Detect the build/orchestration tooling (Taskfile detection)

This is the step that drives the "prefer Task over raw Docker" rule — do not skip it.

```bash
find . -maxdepth 1 -iname "Taskfile*.y*ml"
```
```bash
find . -maxdepth 1 -iname "Makefile*"
```
```bash
find . -maxdepth 1 -iname "compose*.y*ml" -o -maxdepth 1 -iname "docker-compose*.y*ml"
```

**If one or more `Taskfile*.yaml`/`Taskfile*.yml` files exist:**

1. Read the root Taskfile fully (and any environment-suffixed ones found in Step 3).
2. Extract the main entry-point tasks (typically `install`/`build`, `start`, `stop`, `destroy` or similar) and note what each does in one line.
3. Search specifically for tasks whose `cmds:` wrap `docker compose exec` or `docker exec` — e.g. a `stack:exec:<service>:root` family with `exec:<service>:root` aliases. Grep for it directly:
   ```bash
   grep -n "docker compose exec\|docker exec" Taskfile*.y*ml
   ```
4. If such wrapper tasks exist, this project has a documented alternative to raw Docker exec — record the **exact** task name pattern found (don't invent one). This becomes a mandatory line in the `CONTEXT.md` Infrastructure section (Step 8):
   > **Always prefer `task <exact-pattern-found>` over raw `docker compose exec` / `docker exec`** for any container shell/DB/console command.
5. If no such wrapper tasks exist but a Taskfile is present, still note that Task is the build-tool entry point (list its public tasks), but do not fabricate an exec-preference rule that isn't backed by an actual task.

**If no Taskfile exists but a `Makefile` does:** note Make as the build-tool entry point and its key targets. Flag in the final summary (Step 10) that the project could be migrated with the `migrate-makefile-to-taskfile` skill — do not run it automatically.

**If neither exists:** note that there is no wrapping build tool; Docker Compose (or whatever was found) is called directly, and no exec-preference rule is added.

---

## Step 3 — Detect multi-environment layout

Look for environment-suffixed pairs alongside the base files found in Step 2:

```bash
find . -maxdepth 1 -iname "compose.*.y*ml" -o -maxdepth 1 -iname "Taskfile.*.y*ml" -o -maxdepth 1 -iname "docker-compose.*.y*ml"
```

For each environment suffix found (e.g. `alpha`, `beta`, `staging`, `prod`), note the compose/Taskfile pair. Check `README.md` and `~/.ssh/config` (if readable) for bastion-host chains associated with each environment — record the SSH hop pattern (e.g. `prod-bastion-a` → `prod-shop-a`) if documented, otherwise note the environment exists without deployment details.

---

## Step 4 — Detect PrestaShop specifics

From the data gathered in Step 1 plus:

```bash
grep -ri "PS_FF_\|ADMIN_DIR\|_DB_PREFIX\|PS_COUNTRY\|PS_LANGUAGE" .env compose*.y*ml 2>/dev/null
```
```bash
find themes/ -maxdepth 2 -iname "theme.yml" 2>/dev/null
```

For each theme found, read `config/theme.yml` and note its `parent:` (child-theme relationship) and any custom image-type/crop presets. Note relevant feature flags (front container v2, default theme override, etc.) and the DB table prefix.

---

## Step 5 — Identify custom code vs. third-party modules

```bash
ls modules/
```

Split the module list into:
- **Custom/site-specific** — modules whose internal name matches the project slug or an obvious in-house prefix (read `modules/<name>/<name>.php` header if the name is ambiguous). Summarize what each does in 1–2 sentences (main PHP file + any `src/` namespace it exposes).
- **Notable third-party** — group the rest into a short high-level table by business signal (payments, marketing/CRM, reviews/social proof, analytics/SEO, core storefront blocks, PrestaShop Cloud/services). Use the same category vocabulary as the `index-business-units` skill's default taxonomy so the two stay consistent, but keep this section a summary table, not a full module-by-module breakdown — that level of detail belongs to `index-business-units` / `index-prestashop-module`.

---

## Step 6 — Map non-obvious directories

```bash
find . -maxdepth 1 -type d -not -path "./.git" -not -path "./vendor" -not -path "./node_modules" | sort
```

For every top-level directory whose purpose isn't self-evident from PrestaShop's standard layout (e.g. a second admin-style folder, a `.docker/` overlay tree, per-environment `config/` files, sample data folders), peek at 1–2 files inside to confirm its purpose, then note it in one line. Skip directories that are standard PrestaShop layout (`classes/`, `controllers/`, `modules/`, `themes/`, `translations/`, `var/`, `vendor/`, etc.) unless they've been meaningfully altered.

---

## Step 7 — Detect working conventions

```bash
git log --oneline -20
```
```bash
git branch --show-current
```
```bash
git config user.name
```

From the commit log, infer: commit message language (French/English/etc.), whether messages are prefixed with a ticket key (e.g. `HOM-4:`) and what that prefix pattern is, and the main branch name (`git remote show origin` or default branch if determinable, otherwise ask).

---

## Step 8 — Write or update `.claude/CONTEXT.md`

If `.claude/CONTEXT.md` does not exist, write it fresh using the template below.

If it **does** exist, diff your findings against it mentally and show the user a short bullet list of what would be added, changed, or removed, then ask:

> "`.claude/CONTEXT.md` already exists. I'd update it as follows: <bullets>. Reply **'ok'** to apply, or tell me what to keep as-is."

Preserve any hand-written prose you cannot re-derive from the repo (e.g. project narrative, business context) unless the user says to regenerate fully. **Wait for confirmation before overwriting an existing file.**

### Template

```markdown
# <Project Display Name> — Project Context

## What this is

<1–2 paragraphs: what the store is, what PrestaShop version it runs, whether
it's a full source checkout or composer-managed, and any signal about the
project's current phase (young repo, multi-locale rollout, migration in
progress, etc. — infer from git log / branch / translations present).>

## PrestaShop specifics

- **Version**: <x.x.x> — <notable architecture facts, e.g. multi-kernel>.
- **Admin back-office folder**: `<folder>/` <(renamed from default, if so)>.
- **DB table prefix**: `<prefix>`.
- **Default/base theme**: <theme name, parent relationship, key overrides>.
- <Any other relevant feature flags found in Step 4.>
- **Locales**: <list, with default marked>.

## Custom code

<For each custom/site-specific module or theme found in Step 5: what it does,
namespace, key entry points — 1–2 sentences each.>

## Notable third-party modules (business signals)

<Summary table or grouped bullets from Step 5, by category.>

## Infrastructure / environments

<Build tool from Step 2 — Task or Make — with its key entry-point tasks.>

<<If Step 2 found Task wrapper tasks around docker exec, include this exact
line, substituting the real pattern found — do not invent one:>>
**Always prefer `task <exact-pattern-found>` over raw `docker compose exec` /
`docker exec`** for any container shell/DB/console command.

<Local services from compose file(s): list service names and what each is.>
<Dev URL(s) if findable in compose/.env/README.>

<<If Step 3 found multiple environments:>>
There are **<N> environments** beyond local dev, each with its own
compose/Taskfile pair<, deployed over SSH via bastion hosts if documented>:
- **<env>** — `compose.<env>.yaml` / `Taskfile.<env>.yaml`<, host chain ...>.

<Required local tooling, if documented in README.>

## Directory map (non-obvious parts)

<One line per directory flagged in Step 6.>

## Working conventions

- <Commit message language/style and ticket-prefix pattern from Step 7.>
- `git user`: `<name>`. Main branch: `<branch>`.
```

Omit any section entirely (heading included) if Step 1–7 turned up nothing for it — do not leave empty headings.

---

## Step 9 — Offer business-unit indexing

After `CONTEXT.md` is written, ask:

> "`.claude/CONTEXT.md` is written. Want me to also index business units for this project? That groups every module/namespace/override into business-unit buckets under `.claude/business-unit/`, with the option to go deeper per module afterwards. Reply **'yes'** to run it now, or **'skip'**."

If the user says yes, invoke the `index-business-units` skill now (continue directly into its Step 1 — don't ask the user to type `/index-business-units` separately). Let it run its own confirmation flow for the BU mapping and its own offer to deep-index individual modules.

If the user says skip, note that `/index-business-units` can be run any time later.

---

## Step 10 — Summary

Report:
- Path to the written/updated `CONTEXT.md` and which sections changed.
- Whether a Task exec-preference rule was added, and the exact pattern recorded (or that none was found).
- If a `Makefile` was found with no `Taskfile`, mention `migrate-makefile-to-taskfile` as an option.
- Whether business-unit indexing was run or skipped.
