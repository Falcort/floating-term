<!--
Release notes template for floating-term (macOS app).
Lives at .github/RELEASE_TEMPLATE.md. GitHub has no native release template: the planner fills
this file and passes it to `gh release create`.

WHEN AND HOW
- Created by the planner once the release PR is merged into `master` (merge commit) and the signed tag x.y.z is pushed:
    gh release create x.y.z --verify-tag --latest --title "🔖 x.y.z — <one-line summary>" --notes-file <filled copy>
  `--verify-tag` is mandatory: the release must use the existing signed tag, never let GitHub create an unsigned one.
  A pre-release (x.y.z-rc.N) uses `--prerelease` instead of `--latest`.
- Title: `🔖 x.y.z — <one-line summary>`. No `v` prefix, an em dash, plain text (no backticks: titles don't render them).

LANGUAGE
- The whole release is in English: title, summary, every section, every table. Keep code identifiers, commit subjects,
  issue and PR titles as they are.

WHERE THE CONTENT COMES FROM
- floating-term keeps no release-notes file in the repository: write each section from the PRs merged since the
  previous tag.

RULES
- Every section stays, in this order. A section with nothing to report reads `_None._` (`_Nothing to do._` for the
  migration guide), so every release has the same shape.
- Optional sections, kept only when they have content: 🔒 Security, ⚡ Performance, 🐛 Fixed. Otherwise those items go
  under ♻️ What changed with their emoji.
- A security item in ♻️ links its advisory; the 🚨 table lists every advisory of the version.
- Never put secrets, tokens, internal URLs or personal e-mail addresses in a release.
-->

> **<The one-line summary, in bold.>** <One or two sentences: what this release brings and who must act.> _<Patch / Minor / Major>, <non-breaking / 💥 breaking>._

| Tag | Date | Type | Compare |
|---|---|---|---|
| `x.y.z` | YYYY-MM-DD | 🩹 Patch / 🚀 Minor / 🏗️ Major · non-breaking / 💥 breaking | [`a.b.c...x.y.z`](https://github.com/Falcort/floating-term/compare/a.b.c...x.y.z) |

## ✨ What's new

- ✨ **<Feature, in bold.>** <What it does and why it matters to the reader.>

## ♻️ What changed

- ♻️ **<Change.>** <Detail.>
- 🐛 **<Fix.>** <Symptom it removes.>

## 💥 Breaking changes

_None._

## 🔄 Migration guide

_Nothing to do._

<!-- What the reader must do, in order, after updating: a minimum macOS change, a newer Swift toolchain needed to
     build the tag, or any step to take once the app is rebuilt and reinstalled. -->

## ↩️ Rollback

<Safe: rebuild a.b.c, nothing to undo. / The steps to go back to a.b.c, in order. / Not possible, and why.>

<!-- How to go back to the previous version if this one misbehaves.
     - Going back means rebuilding the previous tag: `git checkout a.b.c && scripts/build-app.sh` replaces the
       installed app.
     - Say what going back reintroduces (a bug, an advisory, a removed setting). -->

## 🚨 Security advisories

Audited on YYYY-MM-DD against the GitHub Advisory Database.

| Package | Advisories | Severity | Compiled | Status |
|---|---|---|---|---|
| `<package>` <locked version> | [<GHSA-…>](https://github.com/advisories/<GHSA-…>) (<CVE-…>), … | <highest: Critical / High / Medium / Low (CVSS score) / Not rated> | <Yes, via `<dependency>` / No: Package.resolved only / — (removed)> | <✅ Fixed in this release / ⚠️ Fixed in x.y.z / ⚠️ Needs a new version / ⚠️ No fix yet> |

Also flagged, not vulnerabilities: <unmaintained `…`; yanked `…`>.

<!-- Every known advisory this tag fixes OR still ships, so a reader sees the security state of the tag.
     - Source: the GitHub Advisory Database, through the repository's Dependabot alerts
       (`gh api --paginate repos/Falcort/floating-term/dependabot/alerts`, without a state filter), matched against
       the versions pinned in the tagged `Package.resolved`. Advisories keep being published after a release:
       always give the audit date.
     - One row per package, all its advisory ids (GHSA-… links), the highest severity (from the CVSS vector).
       Order: fixed by this release, then compiled, then Package.resolved only.
     - Compiled: whether a target of the package is built by `swift build -c release` on the tagged commit.
       Package.resolved also lists packages the build never compiles (for example a dependency pulled only for
       another platform or trait). Check the build output; its layout depends on the toolchain.
     - A command that fails (build, download, API error, exit code other than 0) is never a result: fix the error and
       run it again. "Nothing found" only counts with exit code 0, and "Package.resolved only" only counts when the
       build succeeded.
     - Explain exploitability in a sentence under the table for anything fixed by the release or compiled and
       rated High / Critical.
     - Nothing found: `_None._` instead of the table. Tag without Package.resolved:
       `_Not audited: no Package.resolved in this tag._` -->

## ⚠️ Known issues

_None._

<!-- Known bugs or limits shipped on purpose, each with who is affected, the workaround, and the issue or
     version that fixes it. Includes a tag moved after publication when a user may have built the old commit. -->

## 🔗 Compatibility

| Works with | Version |
|---|---|
| macOS | ≥ 26 |
| Swift toolchain to build | <version, from `swift --version`> |

<!-- The minimum macOS (also set in Package.swift and Info.plist) and the Swift toolchain needed to build the tag. -->

## 📦 Get it

- 🛠️ Build from the tag: `git checkout x.y.z && scripts/build-app.sh` (ad hoc signed, installed into ~/Applications).
- 🖥️ Platform: macOS ≥ 26.

## 🎯 Resolved issues

| Issue | Title | Closed by |
|---|---|---|
| [#<n>](https://github.com/Falcort/floating-term/issues/<n>) | <issue title> | [#<pr>](https://github.com/Falcort/floating-term/pull/<pr>) |

<!-- Every issue closed by this version.
     - Source: the closing keywords (Closes / Fixes / Resolves #n) in the body of every PR listed in 📜 Commits, plus
       the release PR's. GitHub only links issues by itself for PRs into the default branch, so PRs into `develop`
       show no link: read the bodies (gh pr view <n> --json body).
     - No issue: `_None._` instead of the table. -->

## 📜 Commits

| Commit | Change | PR |
|---|---|---|
| [`<short sha>`](https://github.com/Falcort/floating-term/commit/<full sha>) | <commit subject, without the (#n)> | [#<n>](https://github.com/Falcort/floating-term/pull/<n>) |

<!-- Every commit in the version, oldest first, each with the PR that brought it in.
     - List: git log --reverse --no-merges --format='%H %h %s' <previous tag>..x.y.z
       Merge commits are left out (branch syncs and release merges carry no change of their own).
     - PR: the `(#n)` at the end of the subject (squash merge); drop it from the Change column.
       No `(#n)`: gh api repos/Falcort/floating-term/commits/<sha>/pulls. If the only PR returned is a release PR
       (develop → master), the commit was pushed directly: write `— direct push to <branch>`.
     - Links use the full sha; the link text is the short sha. Subjects stay as written (not translated). -->

## ✅ Release checks

- 🏷️ Tag `x.y.z` → `<short sha>`, signed (GitHub: Verified).
- 🛡️ Tag check CI: [passed](<link to the tag-check run>) <!-- tags on a commit without tag-check.yml: "not run (workflow added later)" -->
- 🔀 Release PR #<n>, merged into `master` with a merge commit.
- 🟢 CI green on the release PR.
