# Next steps

**Now:** S3 (Docs truth-up: threat model and decisions), in `planning`.

**Just done:**
- S1 closed and archived: roadmap entry #133, `.ai/archive/` git-ignored (#134), milestone 1 closed, final ledger in `.ai/archive/S1-next-steps.md`. The two live checks were deferred to #132; "bootstrap-plan reaches a plan" is now ticked there (run 47133908016 on #135 printed "No changes"). The bounty-infra SSM check is still open.
- S1 retro: #135 (open) says in `infra/bootstrap_plan_role.tf` that a plan-role change fails its own PR plan until applied. An upstream claude-workbench issue (`lane.sh prep` always writes `Closes #N`) is drafted for the maintainer to file from the host; the App cannot reach that repo.
- Critic pass: none by this session (no code diff of its own; #135 is a comment-only change).

**Milestone close:** closed — milestone 1, "S1: Pipeline guardrails and IAM hardening" (0 open issues, verify --plan match).

**Next:** plan S3: Docs truth-up: threat model and decisions (milestone 3). `/way-of-working:plan-sprint` can help triage the seven unmilestoned open issues (#71, #106, #107, #118, #123, #124, #132) first; then pick S3's first task and anchor it via `/way-of-working:handoff`. Model: opus (architect).

**HITL Gate: OPEN** — first anchor for milestone 3: the maintainer confirms S3 (Docs truth-up: threat model and decisions) works from milestone 3.

**Pointers:** roadmap `docs/roadmap.md`; sprint plan https://github.com/glunk-works/global-bootstrap/milestone/3
