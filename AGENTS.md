# AGENTS.md — working in a personal fork

This repository is a **personal fork** of the upstream Flutter app
(`github.com/lolvalolee/trainer`). The user changes it for their own needs and
regularly pulls upstream work in. **The user's changes must never be lost.**

Read this before touching git.

---

## 1. Branch layout

| Branch | Purpose | Who pushes |
|---|---|---|
| `my-changes` | the user's own work — **the only branch you commit to** | you, normally |
| `main` | mirror of `upstream/main` — **never commit here** | merge from upstream only |

`main` tracks `origin/main` and is fast-forwarded/merged from `upstream/main`.
User work lives in `my-changes` and is merged into upstream's line only.

---

## 2. Remotes

```
origin    → github.com/lolvalolee/trainer_fork    (this repo)
upstream  → github.com/lolvalolee/trainer         (the original project)
```

If `upstream` is missing:

```bash
git remote add upstream git@github.com:lolvalolee/trainer.git
```

---

## 3. Forbidden operations

These destroy user work. Do not run them, and do not suggest them:

```
git push --force            (on any branch)
git push --force-with-lease (on my-changes or main)
git reset --hard            (on my-changes)
git rebase                  (on pushed branches — rewrites the user's history)
git checkout .              / git restore .   (discards user edits silently)
git clean -fd               (deletes untracked user files)
git branch -D               (deletes the user's branch)
```

The single exception, already performed once and never to be repeated: `main`
was reset to `upstream/main` while the fork still had a placeholder commit.

If a task seems to require any of the above — **stop and ask the user**.

---

## 4. Pulling upstream changes

Always **merge**, never rebase:

```bash
git fetch upstream
git checkout main
git merge --ff-only upstream/main      # main only mirrors upstream
git push origin main

git checkout my-changes
git merge main                         # bring upstream into the user's branch
```

Resolve conflicts **in favour of keeping the user's intent** and say what you
changed. If a conflict is ambiguous (upstream changed the same logic the user
did), stop and ask — do not silently pick a side.

---

## 5. Committing

- Commit to `my-changes`. Never to `main`.
- Commit messages in **English**, one short subject line, a body only when the
  "why" is not obvious.
- Do not commit generated output (`build/`, `.dart_tool/`, build artefacts,
  secrets).
- Run `flutter analyze` (and `flutter test` when it covers the touched area)
  before committing.

---

## 6. Notes about this codebase

The fork inherits the upstream app. Rules that hold here:

- **No translation keys:** do not add or edit `assets/translations/*.json`; put
  phrases inline in the code.
- List screens (`habits`, `regular events`) use singleton cubits: on re-entry
  the screen calls `refresh()` (silent, keeps data on error) instead of `load()`
  (spinner). Follow that pattern for new list screens.
- Unknown `notification_type` values are rendered as a button opening the raw
  message JSON — do not hide them.

---

## 6a. Writing files outside this workspace

The IDE workspace root is **another** checkout of the app
(`/home/alexander/projects/trainer`), so the file-creation tool resolves
relative paths there — not here. A path like
`/home/alexander/projects/trainer_fork/lib/...` passed to it may end up as
`trainer/home/alexander/projects/trainer_fork/lib/...`, i.e. inside the
original repository.

When writing files in this fork:

1. Use `cat > /absolute/path <<'EOF'` (or another command-line write), with the
   **absolute** path;
2. immediately check the result with `ls /absolute/path` **and** with
   `git status` in the fork;
3. if a stray file appeared under `/home/alexander/projects/trainer/home/`,
   move it here and delete the whole `home/` tree there — never leave it, the
   original repo must stay clean.

## 7. Checklist before you push

1. You are on `my-changes`, not `main`.
2. `git fetch upstream && git merge main` done — nothing upstream pending.
3. `flutter analyze` clean.
4. No `--force` in the command you are about to run.
5. The user's previous commits are still visible in `git log`.
