# Prompts worth copying

Swap in the real paths, skills, and done checks. Informal wording works.

## Understand

- `/vibestack:playbook read <thread>. restate the underlying issue in your own words, in plain english.`
- `/vibestack:in-your-own-words <long or messy ask>`
- `/vibestack:sharpen <the prompt you're about to send>`
- `/vibestack:playbook investigate why <symptom>. give me what we know, what data you used, and your best hypotheses. don't change any code yet.`
- `use /vibestack:how to understand <subsystem>. then use /vibestack:why to find out why it broke recently.`
- `/vibestack:recall my work on <topic> from last week, then read <issue>.`
- `/vibestack:teach me why you implemented it this way and not <other way>. what did you trade off?`
- `/vibestack:playbook take over this branch. read the decision log, find what's done, and continue. don't redo finished work.`

## Build

- Bug: `/vibestack:playbook <symptom>. repro first, then fix and verify.`
- Bug in an app: `/vibestack:playbook repro this with /verify-<app>. if it repros on main, fix it and show me a video as proof.`
- Bug with a cheap test: `/vibestack:playbook repro <bug> first. if there's a cheap test path, /vibestack:tdd it. then fix and rerun.`
- Feature: `/vibestack:playbook add <behavior>. <current output> stays byte-identical. verify both.`
- Refactor: `/vibestack:playbook move <code> into one module, zero behavior change. record the current output first and prove it's unchanged after.`
- Perf: `/vibestack:playbook <operation> takes <time> on <fixture>. trace it, fix the measured cause, show me before and after.`

## Design and plan

- `/vibestack:playbook prototype a few options for <feature>. take screenshots or videos for me to compare.`
- `/vibestack:playbook we need <feature>. /vibestack:architect it first, and answer open questions with prototypes. let me review before proceeding.`
- `/vibestack:playbook write a tutorial for how i would use <new package> first. then /vibestack:teach me why it beats the current one.`
- `ask /vibestack:arena for a second opinion on this thread and our approach.`
- `/vibestack:playbook turn this design into a plan. small verifiable PRs, each with its own verification steps.`
- `/vibestack:playbook plan the migration of <library> to <target>. small verifiable PRs. the result must match the original exactly, bugs included.`

## Review and ship

- `/vibestack:interrogate the whole branch, but skeptically. don't change anything yet. no nitpicks unless it's a real bug or regression.` Read the Dropped list too.
- `/vibestack:create-formal-verification-skill prove <property> holds in <module>, even when <steps> interleave or retry.` After merges or refactors in that code: `/vibestack:maintain-formal-verification-skill`.
- `/vibestack:swarm check every package under <dir> against its check script. one worker per package. one report.`
- `/vibestack:playbook open the pr. small ordered commits, evidence in the description.`
- `/vibestack:playbook babysit this pr. get it green.` For status only: `/vibestack:playbook check on pr <number>. anything outstanding?`
- `/vibestack:playbook land the stack.`

## Away and back

- `/vibestack:playbook im going to bed. <goal> in a fresh worktree off <base>. done means <checks>. keep a decision log. don't ask me before committing. /loop until done. if you're truly stuck after a few hours, stop and write up why.`
- `/vibestack:show-me-your-work catch me up on what you did last night.` Read its Attention section first.
- `/vibestack:ketchup` catches you up on this chat since your last message and lists every call that waits on you.
- `/vibestack:playbook full autopilot on this queue. each item is independent.`
- `/vibestack:playbook autopilot these changes, but don't merge. i'll land them.`
- `/vibestack:reflect capture what we learned so the next run doesn't repeat it.` Approve only edits that change a future decision.
- `/vibestack:bro` restates the last reply in plain words.
