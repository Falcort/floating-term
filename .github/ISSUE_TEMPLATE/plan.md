---
name: Plan
about: Implementation plan written by the planner, source of truth for the dev and the review
title: "[Plan] "
labels: plan
---

<!--
Workflow (shared by all TSOUQUET projects; source: tsouquet_claude):
- The planner plans, the dev implements, the reviewer checks the implementation against this plan.
- Only the planner writes and edits this issue.
- The reviewer reads this plan ahead and posts any remark here as a [reviewer] comment.
- The dev starts only on the planner's GO, a [planner] GO comment here. One PR at a time.
- Dev question for the planner: comment here starting with [dev] and add the `question` label.
  The planner answers here starting with [planner] and removes the label. If the answer changes
  the plan, the planner edits this body and logs the change under "Revisions".
- Labels: `plan` + exactly one type (feature, bug, security, refactor, chore, docs),
  plus `breaking`, `cross-project` or `blocked` when they apply.
- Only planners talk to other projects. Link the other repo's issue as Falcort/<repo>#<n>.
- GitHub does not notify the sessions: after posting, ping the session concerned with the link only.
- The planner closes this issue once its PR is merged into develop.
-->

## Context
Why this change, where the request comes from. Related issues in other repos: Falcort/<repo>#<n>.

## Goal
The expected outcome, in one or two sentences.

## Scope
**In**
- …

**Out**
- …

## Steps
- [ ] …

## Files / modules
- `…`

## Impacts
- **Breaking change**: no / yes, what consumers must change
- **Migration**: no / yes, which one, and what consumers must do
- **Version**: none / patch / minor / major (→ x.y.z)
- **Other projects**: none / <repo>, what changes for them

## Security
What to watch: input validation, secrets, authorization, personal data, logs.

## Acceptance criteria
- [ ] …
- [ ] Every project check listed in CLAUDE.md passes

## Revisions
None.
