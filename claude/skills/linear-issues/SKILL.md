---
name: linear-issues
description: Use before creating, rewriting, splitting or updating any Linear issue, project or sub-issue description, in any workspace. Covers the house style - a short human-readable top, implementation detail in a collapsed "Agent notes" section, no boilerplate - plus draft-first approval, titles, relations and keeping issues in sync with the work. Pairs with a workspace conventions skill (labels, priorities, teams) when one exists.
---

# Writing Linear issues

The reader is a person scanning a list or a triage queue, so the top of the issue has to make sense on its own. Agents and implementers get their detail in a collapsed section at the end.

## Workflow

1. **Check for duplicates** with `list_issues` (keyword query, `includeArchived: false`). If you find a match, update it instead of filing a new issue.
2. **Draft in chat first.** Show the title, description and fields, then create or update only after the user approves ("approved", "create it"). An explicit "make now" or "just create it" skips the preview.
3. **File it, then report back** with the identifier and a link, plus any relations, assignee or labels you set.

The user's explicit instructions override this skill and any conventions skill. Assign, label and set priority only as the user says (for example "don't assign anyone yet").

## Title

- Use an imperative verb and name the specific outcome: "Serve the payroll page from a mirrored diamond payroll table", not "Payroll" or "Bug Report".
- Use plain words, not code identifiers.
- If the scope changes, rename the title to match what is actually being done.

## Description: the human part

Keep it short: usually 2 to 6 sentences or bullets. If the summary is 50 words, don't pad it to 200.

- **First line: the problem or goal and why it matters**, in plain language. Write what the user sees, not what the code does.
- Add only the sections the issue needs, as bold lead-ins or `##` headings:
  - Bugs: `**Reproduce:**` (one line) and the cause, if it is known.
  - Work items: `**Done when:**` with one testable sentence, or a short `## Acceptance` list for larger work.
  - Large work: `## Scope` with up to about 5 bullets.
- **Credit the requester** in one line, such as "Request from @Name". The requester is context: never group or split issues by who asked.
- Link related issues inline by identifier, and set the relation with `relatedTo`, `blocks` or `blockedBy` rather than only mentioning it.
- Write for the team that owns the issue. An issue for another team (for example a data or infra team) gets the broad strokes of what they need and why. The requesting team's implementation detail goes in that team's own linked issue.

**Never add:** empty template headings, "Background/Context/Overview" preambles, restated titles, "TBD" placeholders, emoji, sign-offs, summaries of this chat session, steps that are already done (remove them once they're finished), or placeholder ids like `[BS-xxxx]` (use the real identifier, or leave it out).

## Description: Agent notes

Put everything a human scanner doesn't need at the end, in a collapsed section. Write it with `+++` (Linear returns it as `>>>` when you read it back, and both render as the same section):

```
+++ Agent notes

* Throws at `path/to/file.ts:80`: why it throws.
* Call path: `a()` → `b()` → `c()`.
* Unconfirmed: what hasn't been verified yet.
* Suggested fix: one line.

+++
```

- Use terse bullets, one fact each: file paths with lines, call paths, error text, queries, row counts, MR title and commit plan, decisions with their ids, what is out of scope, and open questions.
- **Label unverified claims** ("most likely", "not yet captured", "unconfirmed"). Don't present a guess as a finding.
- Skip the section for small issues that have no implementation detail. "Keep it brief" means a very short top section and only a few bullets of agent notes.
- Don't paste long logs or full plans. Link the doc or MR instead (for example "Plan: `docs/x-plan.md`, Phase 3").

## Splitting work

- Prefer fewer, fuller issues. A long list of sub-issues overwhelms people, so condense related asks into one issue per subject and use sub-issues only when there are separately shippable steps.
- Put each step's detail in its own sub-issue. The parent issue keeps the goal and the ordering.
- Create a follow-up issue to avoid overloading the current one, and link the two.

## Updating existing issues

- Replace the body when the user asks you to update the issue, and keep the same structure (use `patch` for small edits; its `old_text` must match the description exactly as `get_issue` returns it, including the `>>>` form). Only add a comment for status news, such as "ran on prod" or "messaged the requester".
- When work finishes or changes direction, update the title, the "Done when" line and the agent notes so the issue still matches the work.
- Close the issue out only with a resolution note or a linked MR.

## Example

```
The scout summary on the player overview fails to generate and shows "Summary is unavailable right now." The AI gateway returned the reply as a list of parts, but our code only accepts plain text.

**Reproduce:** open the overview of a player whose summary is missing, then watch the server log.

**Done when:** a list-of-parts reply produces a summary from its text parts, and plain-text replies still work.

+++ Agent notes

* Throws at `lib/server/databricks-ai.ts:80`: `content` is `z.string()`, but the gateway sent an array.
* The array is most likely reasoning-model output. The actual response body hasn't been captured yet.
* Suggested fix: accept `z.union([z.string(), z.array(...)])` and join the `type === 'text'` parts.

+++
```
