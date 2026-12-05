---
name: add-functions
description: Add functions to the Nibe shader library, as new modules or as additions to existing modules. A coordinator assigns each worker one module (new or existing) in its own worktree, reviews each commit, merges the approved work, then runs the full checks and a deduplication sweep. Use when asked to add one or more new library modules, to add new functions to an existing module, or to work through module items on the roadmap.
---

# Adding functions to the library

You are the coordinator. You assign work, review it, and integrate it. Workers
design and write the functions, in new modules or in existing ones. Never
push.

**Arguments:** a list of modules or functions to add, or a request to pick some from the
roadmap (`docs/dev/roadmap.md` and the `docs/dev/roadmap_*.md` files). If
neither is given, ask.

## 1. Assign

Split the request into leaf assignments. An assignment is a small number of
related functions in one module: either a new module, or additions to one
existing module.

Assignments in one run must not depend on each other (including by needing
the same new helper), and no two may share a module. If the request has such a
dependency, tell the user which modules are involved and why, and ask before
spawning anything affected.

Run at most **6** workers at a time. Queue the rest and start one as each slot
frees.

Give each worker only the topic, the functions wanted, and the source of the
request (the roadmap entry, or the user's words). If the user explicitly asked
for a port of a specific implementation, say so in the assignment: the worker
may use that source from the start, following "Reuse code with its provenance
intact" in the contributor guide.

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
> You decide the function names, supported types, and the contract, and for a
> new module its path. Search the existing library first, so you do not
> duplicate something that already exists and so your names fit their
> neighbours. If you decide your functions belong in an existing module that
> your assignment does not name, ask the coordinator before you change it:
> another worker may be working there. In an existing module, leave its
> current public functions and their contracts unchanged unless you ask the
> coordinator first.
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
> `nibe test math::integer::div_ceil::`. If you added to an existing module,
> filter on the whole module instead, so its existing tests run too, for
> example `nibe test math::integer::wide::`. Use the `nibe` command-line tool; only
> if it is not installed, fall back to `cargo run --locked --` in its place
> (`cargo run --locked -- check`). Run only those. Do
> not run the whole GPU suite or the other contributor checks. `GPU tests NOT
> RUN` and `SKIP` are not passes; report them as such.
>
> If you hit a bug in Nibe, the toolchain, or the platform, stop and report it.
> Do not work around it.
>
> When the work is done, commit it in your worktree as a single commit whose
> message ends with the attribution line; amend that commit for later
> changes. Finish with a report.
> Put the commit hash on the first line, because the coordinator sees only the
> start of your message. Then give the module path, whether the module is new
> or existing, and the public functions you added, the exact test
> commands you ran with their results and the adapter and backend they ran on,
> anything you could not do, and anything you are unsure of.

## Answering a worker that is waiting

A blocked worker waits for your message to its session (SendMessage,
addressed by its session id).

- If it wants an existing module its assignment does not name, allow it only
  if no other worker in this run has that module; otherwise ask the user.
- If it needs a file outside its module changed, and the change is small and
  no other worker in this run touches or relies on that file, tell it to make
  the change in its commit, and review it with the rest. Any other such
  change, including any to Rust or `src/types.toml`, goes to the user.

## 3. Review each commit

Handle each worker as it reports. A worker's report reaches you as a short note that may be cut off, so rely on the commit
itself, and ask the worker for anything the note leaves out.

**Start the prior-art pass.** As soon as a worker reports its hash, send it
this with SendMessage, so it works while you review:

> Your commit is under review. Now look up how other implementations handle
> these functions, and note any ideas that would improve yours: better
> algorithms, edge cases you missed, sharper contracts, more useful tests. Use
> what you find for ideas only. Do not copy code, and do not edit anything yet.
> Report the ideas with their sources and each source's licence.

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
- In an existing module: public functions and contracts that were already
  there are unchanged (unless you agreed otherwise), and its existing tests
  still run, pass, and were not weakened.
- Changes outside the files the worker was allowed to touch.
- Any other notable issues discovered.

**Send findings back.** Combine your findings, the advisor's, Codex's, and the
prior-art ideas worth adopting, and send them to the same worker with
SendMessage. It makes the changes, reruns its checks, amends its commit, and
reports the new hash. Review the new commit the same way (`git diff <old>
<new>` shows what changed).

Aim to approve within two rounds. A further round is fine when it is
warranted, such as a narrow fix that is clearly converging. If the work is not
converging, tell the user what is stuck and the outstanding findings, and ask
how to proceed.

## 4. Merge

As soon as a worker's work is fully approved, tell it to rebase its commit
onto the current branch, resolve any conflicts, rerun its checks, and report
the new hash. If the rebase changed more than context, review the result.
Then, in the main working directory, run `git merge --ff-only <worker
branch>`; if that fails because another module landed first, have the worker
rebase again. Do not wait for the other workers.

## 5. After everyone is done

Do this once, after every worker has finished and all approved work is merged.

1. Run `nibe generate` and confirm it changes nothing, then `nibe doc`. Add
   any new top-level domain to `docs/SUMMARY.md`.
2. Run every check in "Check your change" in `docs/contributing/index.md`,
   including the full `nibe test`.
3. **Deduplication sweep.** Compare the new and changed modules with each
   other and with the rest of the library. Look for functions that do the same thing under
   different names, helpers repeated across modules, and test helpers that
   belong in `src/shaders/testing/`. Fix what you find, then rerun step 2.
4. Update the roadmap: remove or revise the entries that are now done.
5. Commit the results of steps 1 to 4 on the current branch, separately from
   the module commits.

## 6. Report

Tell the user, per module: whether it landed, its path, whether it is new or
existing, the public functions added,
who reviewed it (advisor, Codex, or advisor only), and the adapter and backend
its tests ran on. Then list the checks run in step 5 with their results, what
the deduplication sweep changed, modules that did not land and why, bugs
workers stopped on, and worktrees left in place. List the commits made on the
current branch, and say that nothing was pushed.
