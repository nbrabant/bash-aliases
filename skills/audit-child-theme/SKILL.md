# Skill: audit-child-theme

Analyse the templates of a PrestaShop child theme against the parent `classic-rocket` theme, classify each override by type, and write a structured roadmap file.

## Usage

```
/audit-child-theme <theme-name>
```

- `theme-name` — directory name of the child theme under `themes/` (e.g. `madeco`, `oviala`, `mobeventpro`)

If `theme-name` is missing or not provided as an argument, ask:
> "Which child theme should I audit? (directory name under `themes/`)"

Verify that `themes/<theme-name>/templates/` and `themes/classic-rocket/templates/` both exist before proceeding. Stop with a clear error if either is missing.

---

## Steps

### Step 1 — Collect template lists

Run in parallel:

```bash
find themes/<theme-name>/templates -type f -name "*.tpl" | sort
find themes/classic-rocket/templates -type f -name "*.tpl" | sort
```

### Step 2 — Diff every child template against its parent counterpart

For each file found in the child theme, run:

```bash
diff themes/<theme-name>/templates/<relative-path> themes/classic-rocket/templates/<relative-path>
```

Run all diffs **in parallel** to minimise round-trips.

For files where no parent counterpart exists (same relative path not present in `classic-rocket`), note that explicitly — it informs the **overrided** classification.

### Step 3 — Classify each template

Assign one of the four categories below based on the diff result and the template content:

| Category | Criteria |
|---|---|
| **unchanged** | Diff is empty — the child template is a byte-for-byte copy of the parent. It adds no value and should be deleted. |
| **extended** | The child template opens with `{extends file='parent:<path>'}` and overrides only named `{block}` sections. Already the correct pattern — keep as-is. |
| **refacto** | The child template is a full copy of the parent with a small number of targeted changes (a CSS class, a hook call, a block of a few lines). These changes could be expressed as `{extends}` + block overrides without modifying the parent. Flag for conversion. |
| **overrided** | The template is fundamentally different from the parent (different HTML structure, shop-specific hardcoded content, entirely different data schema) OR has no parent counterpart. A `{extends}` approach would require invasive refactoring of the parent or is simply not appropriate. Keep as a full override. |

**Decision heuristics**:
- If the diff is empty → **unchanged**
- If the file starts with `{extends file='parent:...'}` → **extended**
- If the diff touches ≤ ~15 lines and the changes are localised to one or two areas → **refacto**
- If the diff is large, contains hardcoded shop-specific text/URLs, uses a different data schema, or has no parent file → **overrided**

### Step 4 — Write the roadmap file

Create `.claude/roadmap/theme/` if it does not exist, then write `.claude/roadmap/theme/<theme-name>.md`.

Use the structure below exactly. For each template, include a short **Note** column explaining the key difference from the parent (one sentence). Omit a section entirely if it has no entries.

```markdown
# <ThemeName> — Template Audit vs classic-rocket

Parent theme: `themes/classic-rocket`
Child theme: `themes/<theme-name>`

---

## unchanged — simple duplication, template should be removed

| Template | Note |
|---|---|
| `<path>` | Byte-for-byte identical to parent |

---

## extended — already extends parent correctly, keep as-is

| Template | What is overridden |
|---|---|
| `<path>` | `{block name='...'}` — <one sentence> |

---

## refacto — full copy with small targeted changes; convert to `{extends}` + block override

| Template | Change to extract |
|---|---|
| `<path>` | <one sentence describing the delta> |

---

## overrided — shop-specific or too divergent to extend

| Template | Reason |
|---|---|
| `<path>` | <one sentence> |
```

### Step 5 — Confirm

After writing the file, report:
- Path written: `.claude/roadmap/theme/<theme-name>.md`
- Count per category (unchanged / extended / refacto / overrided)
- Any notable findings (e.g. stale hardcoded content, missing parent equivalent, artifact/debug strings left in a template)
