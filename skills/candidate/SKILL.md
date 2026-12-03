---
name: candidate
description: Analyze a job posting from its URL, score its fit against Nicolas Brabant's profile and expectations, and draft a cover letter saved to his Google Drive folder. Use when the user runs /candidate <url> or asks to evaluate or apply to a job posting.
argument-hint: <url de l'offre>
---

# candidate

Language: everything this skill says to the user, every analysis and every letter is in **French**. This overrides the global English-only rule for this skill only; do not carry French over to other work.

Argument: the job posting URL (`$ARGUMENTS`). If it is missing, ask for it and stop.

Facts about the candidate live in two files next to this one (they are git-ignored, so a fresh clone does not have them):
- `profile.md`: experience, figures, gaps, English level.
- `expectations.md`: salary, location, target roles.

Never invent a skill, figure, title, degree or experience. If the letter needs a fact that is not in `profile.md`, ask the user.

## 0. Generate the candidate files if missing

Check that both files exist in this skill's directory (`~/.claude/skills/candidate/`). If both exist, read them and go to step 1. Otherwise generate only the missing one(s), then continue.

**`expectations.md` missing.** Ask the user (AskUserQuestion, in French): target salary, geographic perimeter, target job types, preferred or refused sectors, on-call availability, remote preference. Write the file as a short bullet list, one line per criterion, with "non précisé" for anything left open.

**`profile.md` missing.** Build it from the user's real documents, never from guesses:
1. Open the Indeed resume editor (https://fr.indeed.com/onboarding/resume-editor) in the built-in browser, click "Modifier le CV" and read it with `get_page_text`. Also read the LinkedIn profile if the user gives the URL. If a page is blocked or needs a login, ask the user to paste the CV instead.
2. Write a draft with these sections, in French: `Coordonnées` (letter header), `Situation` (current contract title, diploma and level, languages with level), `Expérience` (one bullet per position, keeping every figure of the source), `Compétences`, `Écarts assumés` (missing degree, management, sector, tools, language level), `Ton et structure des lettres` (point to this file).
3. Ask the user, in French, for what the documents do not say: exact contract title, diploma level, language level, honest gaps, any figures worth citing. Show the draft and wait for an explicit validation before writing the file.

Tell the user in French which files were generated and where, and remind them they are git-ignored.

## 1. Read the posting

Open the URL in the built-in browser (`mcp__Claude_Browser__*`, load its skill first) and read it with `get_page_text`. Extract: job title, company, location, remote policy, salary, contract, required profile (degree, experience, management, stack, languages), nice-to-haves, and missions. If the page is blocked, needs a login or shows a captcha, tell the user and stop; never bypass a captcha.

## 2. Score the fit (out of 100)

| Axis | Points | What it measures |
|---|---|---|
| Hard requirements | 25 | Degree, sector, management, years of experience explicitly required |
| Technical skills | 25 | Overlap between the stack/skills asked and `profile.md` |
| Seniority and role type | 20 | Developer senior, Tech Lead or Responsable SI scores high; a pure director or unrelated role scores low |
| Expectations | 20 | Salary above 40 k€ (0 if stated below; neutral if absent), location in the Lille metropolitan area (0 if outside and not fully remote), role type |
| Growth margin | 10 | How credible the stated gaps are to close, given the track record |

Score each axis with a one-line justification quoting the posting, then give the total. List the gaps honestly, including the ones that cannot be hidden (degree, management, sector, English).

## 3. Decision thresholds

- **Below 45**: verdict "Passer". Give the analysis and stop. Write no letter.
- **45 to 70 inclusive**: verdict "À relire". Give the analysis, then ask the user to confirm before writing anything. Write the letter only on an explicit yes.
- **Above 70**: verdict "Go". Write the letter without asking, then save it.

## 4. Write the letter

French, about one page, formal but direct. Same structure as the OVHcloud letter:
1. Hook on the challenge of the role, in the posting's own terms.
2. Concrete proof from `profile.md`, with the real figures (for example 4 h to 15 min, 2 h to 5 min), tied to what the posting asks.
3. A short paragraph of frankness about the real gaps (only those that matter for this posting), with what offsets them. No excuses, no exaggeration.
4. Practical closing (location, availability), and, when the posting is a stretch, openness to an adjacent role.

Header: sender block on the left; recipient and date right-aligned (`Ville, le <date du jour>`); bold subject line `Objet : Candidature – <poste>`; justified body; closing line and signature on the left. Keep no `[crochets]` in the final letter: ask the user for missing facts instead.

## 5. Save to Google Drive

Folder: https://drive.google.com/drive/u/1/folders/1jHFFHfyK1Z2a8Q4fM2JNiy0iMX6jq76r

Name: `Lettre – <Entreprise> – <Poste> – AAAA-MM-JJ`.

No Drive connector exists, so use the built-in browser, the way the OVHcloud letter was done:
1. Open the folder, create a new Google Doc in it, rename it.
2. Type the letter with the `type` action, applying alignment with `ctrl+shift+r` (right), `ctrl+shift+l` (left), `ctrl+shift+j` (justify) and `ctrl+b` for the subject.
3. Typing `@` in the e-mail address opens a smart-chip menu showing calendar events: press `Escape` and choose nothing.
4. Wait about 2 seconds after each action before reading a screenshot; the UI lags.
5. For corrections use Find and replace (`ctrl+h`, regex on), never double-click selection plus typing, which duplicated text.
6. Re-read the whole document on screen before reporting.

If the browser cannot reach Drive, save the letter as a Markdown file in the current working directory, say so, and give the path.

## 6. Report

End with a short French summary: verdict, score and per-axis scores, main gaps, link or path of the saved letter. Never send an application or contact the company; the user does that.
