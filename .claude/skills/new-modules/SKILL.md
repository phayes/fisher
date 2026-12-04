---
name: new-modules
description: Add new Nibe shader modules, or new functions in existing modules, in parallel. A coordinator assigns each worker one module (new or existing) in its own worktree, reviews each commit, merges the approved work, then runs the full checks and a deduplication sweep. Use when asked to add one or more new library modules, or to work through module items on the roadmap.
---

# Adding new modules

You are the coordinator. You assign work, review it, and integrate it. Workers
design and write the modules.

**Arguments:** a list of modules to add, or a request to pick some from the
roadmap (`docs/dev/roadmap.md` and the `docs/dev/roadmap_*.md` files). If
neither is given, ask.

## 1. Assign

Split the request into leaf assignments. An assignment is a small number of
related functions in one module: either a new module, or additions to one
existing module.

Never assign work where one assignment might depend on another being written
in this run, in either direction. That includes two assignments that would
both need the same new helper. Never give two workers in one run the same
module, new or existing: no two workers may touch the same template or test
template. If the request looks like it has such a dependency, do
not resolve it yourself: tell the user which modules are involved and why,
and ask how to proceed before spawning anything that is affected.

Run at most **6** workers at a time. Queue the rest and start one as each slot
frees.

Give each worker only the assignment: the topic, the functions wanted, and
where the request came from (the roadmap entry, or the user's words). The
worker decides the module path, function names, supported types, and contract.
Do not decide those for it.

## 2. Spawn workers

Start each worker as a full session of its own, in its own worktree, that the
user can open, watch, and talk to directly. Do not use subagents (the Agent
tool) for workers. In the Claude desktop app, that is
`mcp__ccd_session__start_session` with `initiation: "user_asked"`,
`context: "fresh"`, and `use_worktree: true`, one call per worker, with a
short `name` taken from the assignment. If no tool for starting sessions is
available, stop and tell the user.

The user may steer a worker themself. Treat a worker's latest commit and
report as the truth, even where they differ from the assignment you gave.

Use this brief, filling in the assignment:

> You are adding functions to Nibe, working alone in your own worktree. They go
> in one module: a new one, or the existing one your assignment names.
>
> **Assignment:** <topic, functions wanted, source of the request, and the
> existing module if the functions extend one>
>
> Other work happening right now, which you must stay clear of:
> <the other workers' assignments>
>
> Read `AGENTS.md` and `docs/contributing/index.md`, then the guides it links
> for writing shaders, contracts, style, and tests (and collectives, if your
> module uses the workgroup). Follow them.
>
> You decide the function names, supported types, and the contract, and for a
> new module its path. Search the existing library first, so you do not
> duplicate something that already exists and so your names fit their
> neighbours. In an existing module, leave its current public functions and
> their contracts unchanged unless you ask the coordinator first.
>
> **Do not look up other implementations.** Write the first version from the
> contributor guides, the existing library, and your own knowledge. No web
> search, no reading other libraries' source. This keeps the licensing clean.
> You will be asked to look at prior art later.
>
> **Files you may change:** your module's template, its test templates (new
> or existing), and the generated `shaders/` output for your module. Do not
> change `src/types.toml`, `src/shaders/testing/`, other shared `.j2` files,
> other modules, `docs/`, or any Rust. If you need one of those changed, stop, tell
> the coordinator what you need and why, and wait for instructions.
>
> **Checks:** run `nibe generate`, then `nibe check`, then `nibe test` with
> one filter per test file you wrote, for example
> `nibe test math::integer::div_ceil::`. Use the `nibe` command-line tool; only
> if it is not installed, fall back to `cargo run --locked --` in its place
> (`cargo run --locked -- check`). Run only those. Do
> not run the whole GPU suite or the other contributor checks. `GPU tests NOT
> RUN` and `SKIP` are not passes; report them as such.
>
> If you hit a bug in Nibe, the toolchain, or the platform, stop and report it.
> Do not work around it.
>
> When the work is done, commit it in your worktree and finish with a report.
> Put the commit hash on the first line, because the coordinator sees only the
> start of your message. Then give the module path and the public functions you added, the exact test
> commands you ran with their results and the adapter and backend they ran on,
> anything you could not do, and anything you are unsure of.

## Answering a worker that is waiting

A worker that needs a file outside its own module changed will stop and ask
you. Answer it with a message to its session (SendMessage, addressed by its
session id); it is blocked until you do.

- If the change is small and no other worker in this run touches or relies on
  that file, tell the worker to make it and include it in its commit. Review it
  with the rest of the commit.
- Otherwise, including any change to Rust or to `src/types.toml`, ask the user
  how to proceed and pass the answer on.

## 3. Review each commit

Handle each worker as it reports; do not wait for the others. A worker's
report reaches you as a short note that may be cut off, so rely on the commit
itself, and ask the worker for anything the note leaves out.

**Start the prior-art pass.** As soon as a worker reports its hash, send it
this with SendMessage, so it works while you review:

> Your commit is under review. Now look up how other implementations handle
> these functions, and note any ideas that would improve yours: better
> algorithms, edge cases you missed, sharper contracts, more useful tests. Use
> what you find for ideas only. Do not copy code, and do not edit anything yet.
> Report the ideas with their sources and each source's licence.

If the user explicitly asked for a port of a specific implementation, the
worker may use that source from the start. Put that in its assignment, and
have it follow "Reuse code with its provenance intact" in the contributor
guide.

**Review.** Read the commit yourself (`git show <hash>`), including the
generated WESL and the tests. Then, with the diff in your context, call the
`advisor` tool. If Codex subagents are available, also give a read-only Codex
agent the hash and worktree path and ask for an independent review against the
contributor guides. Review for:

- A contract that states the domain, result, and failure cases, and an
  implementation that keeps it at the boundaries.
- Tests that can fail (see `AGENTS.md`), cover every specialization, and check
  against independent expected values.
- Names, module placement, and comments that fit the existing library and the
  style guide.
- Changes outside the files the worker was allowed to touch.
- Any other notable issues discovered.

**Send findings back.** Combine your findings, the advisor's, Codex's, and the
prior-art ideas worth adopting, and send them to the same worker with
SendMessage. It makes the changes, reruns its checks, commits, and reports the
new hash. Review the new commit the same way. A prior-art idea adopted here
gets reviewed like any other change; do not reopen prior art after that.

After two rounds without approval, stop. Leave the worktree as it is and
record the module as not landed, with the outstanding findings.

## 4. Merge

As soon as a worker's work is fully approved, bring its commits into the main
working directory with `git cherry-pick --no-commit <hash>` (every commit the
worker made since its base, in order), then commit them on the current branch
as one commit per module. Use the worker's commit message, ending with the
attribution line. Do not wait for the other workers, and do not push. Do not
disturb changes already in the working directory that are not part of this
module. If a pick conflicts, stop and ask the user.

## 5. After everyone is done

Do this once, after every worker has finished and all approved work is merged.
Not before.

1. Run `nibe generate` and confirm it changes nothing, then `nibe doc`. As
   for workers, fall back to `cargo run --locked --` only if `nibe` is not
   installed. Add any new top-level domain to
   `docs/SUMMARY.md`.
2. Run every check in "Check your change" in `docs/contributing/index.md`,
   including the full `nibe test`.
3. **Deduplication sweep.** Compare the new modules with each other and with
   the existing library. Look for functions that do the same thing under
   different names, helpers repeated across modules, and test helpers that
   belong in `src/shaders/testing/`. Fix what you find, then rerun step 2.
4. Update the roadmap: remove or revise the entries that are now done.
5. Commit the results of steps 1 to 4 (regenerated docs, deduplication
   fixes, roadmap) on the current branch, separately from the module commits.
   Do not push.

## 6. Report

Tell the user, per module: whether it landed, its path and public functions,
who reviewed it (advisor, Codex, or advisor only), and the adapter and backend
its tests ran on. Then list the checks run in step 5 with their results, what
the deduplication sweep changed, modules that did not land and why, bugs
workers stopped on, and worktrees left in place. List the commits made on the
current branch, and say that nothing was pushed.
