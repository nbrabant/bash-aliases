# Skill: security-audit-prestashop-module

Audit an existing PrestaShop module for security vulnerabilities, then write a `roadmap.md` in `.claude/modules/<modulename>/` ranking every finding by severity.

## Trigger

User types `/security-audit-prestashop-module` or asks to "audit", "secure", or "review security" of a PrestaShop module.

---

## Step 1 — Identify the module

Ask the user which module to audit. List the directories found under `modules/` as options.

```bash
ls modules/
```

Accept a module name or path. Do not proceed until the module name is confirmed.

---

## Step 2 — Ensure CONTEXT.md exists

Check whether `.claude/modules/<modulename>/CONTEXT.md` already exists:

```bash
test -f .claude/modules/<modulename>/CONTEXT.md && echo "exists" || echo "missing"
```

- If it **exists**: read it to get an overview of the module's structure and surface before diving into the source.
- If it **does not exist**: run the `/index-prestashop-module` skill first for this module, then continue. Do not skip this — the CONTEXT.md is required to scope the audit correctly.

---

## Step 3 — Read all source files

Run **all of the following in parallel**. Never skip a category.

### 3.1 Full file tree (excluding vendor)
```bash
find modules/<modulename> -not -path "*/vendor/*" -not -path "*/.git/*" | sort
```

### 3.2 Main module PHP file
Read `modules/<modulename>/<modulename>.php` in full.

### 3.3 All PHP files (excluding vendor)
```bash
find modules/<modulename> -name "*.php" -not -path "*/vendor/*" | sort
```
Read every file returned, in parallel Read calls.

### 3.4 All Smarty templates
```bash
find modules/<modulename> -name "*.tpl" | sort
```
Read every `.tpl` file in parallel.

### 3.5 All SQL files and upgrade scripts
Read every `.sql` file and every file under `modules/<modulename>/upgrade/`.

### 3.6 JavaScript files
```bash
find modules/<modulename>/views -name "*.js" 2>/dev/null | sort
```
Read every `.js` file in parallel.

### 3.7 Config and services
Read `modules/<modulename>/composer.json` and `modules/<modulename>/config/services.yml` if they exist.

---

## Step 4 — Analyse for security issues

Go through every file read in Step 3 and check for the patterns below. For each finding note:
- **File path and approximate line number**
- **Vulnerable pattern / code snippet** (short excerpt, ≤ 3 lines)
- **Attack scenario** (one sentence: what an attacker could do)
- **Fix guidance** (one sentence: what the developer must do)

### P0 — Critical

| ID | Pattern to look for |
|---|---|
| P0-SQL | Raw SQL with string concatenation using request input: `'SELECT ... ' . $_GET[...]`, `'... WHERE id = ' . Tools::getValue(...)` without `(int)` cast or `pSQL()` |
| P0-XSS-BACK | Unescaped output in back-office controllers: `echo $_GET[...]`, `echo Tools::getValue(...)` without `htmlspecialchars()` or `htmlentities()` |
| P0-XSS-TPL | Smarty variables echoed without escaping in templates: `{$variable}` instead of `{$variable|escape:'html':'UTF-8'}` on user-controlled values |
| P0-RCE | Use of `eval()`, `exec()`, `system()`, `shell_exec()`, `passthru()`, `proc_open()`, `popen()` with any user-controlled input |
| P0-LFI | `include` / `require` / `include_once` / `require_once` with user-controlled path fragments |
| P0-CSRF | Admin form `postProcess()` or equivalent that writes data without checking `Tools::getAdminTokenLite()` or `$this->token` |
| P0-UNAUTH | Public-facing AJAX endpoints (files in `controllers/front/`) that perform privileged actions without checking `$this->context->customer->isLogged()` |

### P1 — High

| ID | Pattern to look for |
|---|---|
| P1-RAW-INPUT | Direct use of `$_GET`, `$_POST`, `$_REQUEST`, `$_COOKIE`, `$_SERVER` instead of PrestaShop's `Tools::getValue()` |
| P1-SQL-WEAK | `pSQL()` applied to the whole expression rather than to each individual value; `intval()` used on values that could be arrays |
| P1-OPEN-REDIRECT | `Tools::redirect()` or `header('Location: ...')` with a URL built from user input |
| P1-UPLOAD | File upload handling without MIME type validation, extension whitelist, or storage outside the webroot |
| P1-MASS-ASSIGN | `ObjectModel::hydrate()` or direct DB writes using an unfiltered array of request values |
| P1-DESERIALIZE | `unserialize()` on user-supplied input (cookies, request params, session data) |
| P1-HARDCODED-SECRET | API keys, passwords, tokens or private credentials stored as PHP constants or string literals in source files |
| P1-PRIV-ESCALATION | Back-office controller or AJAX endpoint reachable without employee authentication (`AdminController` without proper ACL, missing `isLogged()`) |

### P2 — Medium

| ID | Pattern to look for |
|---|---|
| P2-INFO-LEAK | `var_dump()`, `print_r()`, `debug_backtrace()`, raw exception messages echoed in production paths |
| P2-DIR-INDEX | Directories (e.g. `views/`, `src/`, `translations/`, `upgrade/`) without an `index.php` redirect file |
| P2-PS-VERSION-GUARD | PHP file at the module root (or controllers) missing `if (!defined('_PS_VERSION_')) { exit; }` |
| P2-STRICT-TYPES | PHP file missing `declare(strict_types=1)` — allows type-juggling exploits |
| P2-LEGACY-ESCAPE | Use of deprecated `addslashes()`, `mysql_real_escape_string()`, or manual escaping instead of `pSQL()` |
| P2-REFLECTED-VALUE | Config values written directly back into HTML admin pages without escaping |
| P2-COOKIE-FLAG | Session cookies set without `Secure` / `HttpOnly` flags |
| P2-LOG-SENSITIVE | Logging of passwords, tokens, customer PII, or credit-card-like data to log files |

### P3 — Low / Hardening

| ID | Pattern to look for |
|---|---|
| P3-DEBUG-CODE | `die()`, `exit()` with raw messages, commented-out `var_dump`, leftover test routes or hardcoded test IDs |
| P3-OVERLY-BROAD-SQL | `SELECT *` queries on large tables with no LIMIT when called from a hook that runs on every page |
| P3-CHMOD | `chmod()` calls setting world-writable permissions (0777, 0666) |
| P3-WEAK-RAND | `rand()` or `mt_rand()` used for security-sensitive tokens instead of `random_bytes()` / `random_int()` |
| P3-NOVALIDATE-EMAIL | Email addresses built from user input and sent without proper validation (missing `Validate::isEmail()`) |
| P3-UNUSED-HOOK | Hooks registered in `install()` whose handler method is empty or does nothing — unnecessary attack surface |

---

## Step 5 — Write `roadmap.md`

Create the directory `.claude/modules/<modulename>/` if it does not exist, then write `.claude/modules/<modulename>/roadmap.md`.

Use the exact template below. List every finding under the correct severity section. **Sort findings within each section by exploitability** (most likely to be exploited first). Omit an entire section (heading included) if it has zero findings. Do not invent findings that are not supported by the source code.

```markdown
# <ModuleDisplayName> — Security Roadmap

> Generated by `/security-audit-prestashop-module` on <YYYY-MM-DD>.
> Source: `modules/<modulename>/` — <N> PHP files, <N> templates, <N> JS files analysed.

---

## P0 — Critical (fix before any production deployment)

### [P0-XXX] <Short title>

- **File**: `modules/<modulename>/path/to/file.php` line ~<N>
- **Pattern**: `` `<short code excerpt>` ``
- **Risk**: <One sentence — what an attacker can do and the impact.>
- **Fix**: <One sentence — the exact API call or change to make.>

---

## P1 — High (fix in current sprint)

### [P1-XXX] <Short title>

- **File**: `modules/<modulename>/path/to/file.php` line ~<N>
- **Pattern**: `` `<short code excerpt>` ``
- **Risk**: <One sentence.>
- **Fix**: <One sentence.>

---

## P2 — Medium (fix before next minor release)

### [P2-XXX] <Short title>

- **File**: `modules/<modulename>/path/to/file.php` line ~<N>
- **Pattern**: `` `<short code excerpt>` ``
- **Risk**: <One sentence.>
- **Fix**: <One sentence.>

---

## P3 — Low / Hardening (fix when touching the file)

### [P3-XXX] <Short title>

- **File**: `modules/<modulename>/path/to/file.php` line ~<N>
- **Pattern**: `` `<short code excerpt>` ``
- **Risk**: <One sentence.>
- **Fix**: <One sentence.>

---

## Summary

| Severity | Count |
|---|---|
| P0 Critical | <N> |
| P1 High | <N> |
| P2 Medium | <N> |
| P3 Low | <N> |
| **Total** | **<N>** |
```

Rules for writing the file:
- Each finding gets its own `###` subsection with the severity ID prefix (e.g. `[P0-SQL]`).
- One finding per occurrence: if the same pattern appears in multiple files, create one entry per file.
- The "Pattern" field must be a real code excerpt from the source, not a generic description.
- Never add a finding for code that is not present in this module's source.

---

## Step 6 — Confirm

After writing the file, report to the user:

- Path written: `.claude/modules/<modulename>/roadmap.md`
- Finding counts per severity (P0 / P1 / P2 / P3)
- The single most urgent finding (P0 if any exist, otherwise P1) in one sentence
- Whether any P0 findings should block a production deployment
