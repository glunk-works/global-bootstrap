# Next steps

**Now:** S1 (Pipeline guardrails and IAM hardening): implementing. #30, #100 and #103 have merged. Specs for #43, #44 and #68 are next.

**Just done:**
- **Merged lanes:** #108 (#30, read-only PR plan role plus the `bootstrap-plan` workflow, `0dbd497`), #110 (#100, validate runs `tofu test` and parse-checks `apply.ps1`, `73eb0c2`) and #111 (#103, `prevent_destroy` on the findings archive, `f704a69`). The #108 apply planned 2 to add, 0 to change, 0 to destroy.
- **#113 (`4f884c2`):** `.github/` is now in `code_paths`, so a workflow-only PR gets the review gate.
- **#7 triage:** retitled as the phased S3-lockfile decision and placed on S3 as step 11, after #56. Its steps 1 and 4 were filed as #106 and #107, both deliberately left unmilestoned. A GB-D draft is posted on #7.
- **Plan-sprint findings pass:** #109 and #112 combined into #114 (one finding declined, already done by #110) and closed. #114 placed on S1. #71 still held.

**Next:** task #43 — hand over the spec commands for #43, #44 and #68 (the maintainer has reacted on each). Review each posted spec before the maintainer reacts. Then prep the reacted specs as lanes, running file-disjoint ones in parallel (`lane.sh groups 1`). #114 needs the maintainer's reaction on the issue before its spec. Model: opus (architect) for this driver session, which reviews specs, preps lanes and hands over `wowl` commands, and never builds. Sonnet (coder) for each lane.

**HITL Gate: OPEN** — driver session: on resume, state the S1 order (specs for #43, #44 and #68, lanes in parallel where their files are disjoint; #114 awaits the maintainer reaction on the issue) and wait for the maintainer go; the driver never builds a task itself.

**Pointers:** roadmap `docs/roadmap.md`; sprint plan https://github.com/glunk-works/global-bootstrap/milestone/1
