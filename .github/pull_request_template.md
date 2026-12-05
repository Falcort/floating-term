<!--
Workflow (shared by all TSOUQUET projects; source: tsouquet_claude):
- Opened by the dev once the plan is implemented. Base branch: develop.
  Branch name: <type>/<issue>-<slug>, type = feat | fix | refactor | chore | docs | ci (e.g. feat/12-login-form).
- Title: Conventional Commits, e.g. `feat(auth): …`, `fix: …`; add `!` for a breaking change (`feat(api)!: …`).
- Labels: the plan's type label, plus `breaking` / `cross-project` when they apply.
- Dev and reviewer discuss here. Every comment starts with its author's role: [dev], [reviewer] or [planner].
- A problem with the plan itself: comment here and add the `question` label. Dev, reviewer and planner
  settle it here; the planner updates the issue if the plan changes.
- All sessions share one GitHub account, and GitHub refuses approve / request changes on your own PR:
  the reviewer posts a comment review whose first line is `[reviewer] Verdict: approved`
  or `[reviewer] Verdict: changes requested`.
- GitHub does not notify the sessions: after posting, ping the session concerned with the link only.
- The user merges once the verdict is approved.
-->

Closes #

## Summary
What this PR does, in a few sentences.

## Plan coverage
The plan's steps, ticked when done. An unticked step says why.
- [ ] …

## Deviations from the plan
None. / What differs and why, with a link to the comment where the planner agreed.

## Impacts
- **Breaking change**: no / yes, what consumers must change
- **Migration**: no / yes, which one, and what consumers must do
- **Version**: none / x.y.z

## Verification
- [ ] Every project check listed in CLAUDE.md passes
- [ ] New or changed behaviour is covered by tests
- How it was tested: …

## Visual QA
UI changes only: a screenshot of every changed screen, state and size, each opened zoomed (alignment, overlap, clipping, contrast). Otherwise: "Not a UI change."

## User checks
What only the user can verify (real input devices, sign-in, their own devices), or "None."

## Security
What was checked, or "nothing relevant".
