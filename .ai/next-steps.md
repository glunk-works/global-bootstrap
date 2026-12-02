# Next steps

**Now:** S1 (Pipeline guardrails and IAM hardening) — implementing; specs approved for #17, #74 and #6.

**Just done:**
- Closed 10 issues already fixed or duplicated: #10, #29, #52, #53, #62 (fixed); #59 (superseded by GB-D9); #61, #60, #63, #47 (duplicates of #68, #67, #67, #55). Each has a comment citing the evidence.
- Narrowed #6's title and body to its one open gap (the bounty-infra plan role's findings Deny lacks `kms:`); filed #82 (stale `docs/roadmap.md`) into S3, and rewrote S3's build order to drop the closed items.
- Specs drafted by `wowl -Spec` sessions, reviewed by the driver and approved with a maintainer reaction: #17, #74 and #6.

**Next:** task #17 — build the approved spec on #17 as a lane, with #74 as a parallel lane; start #6 after #17 merges (it shares `infra/project_policies.tf` and an adjacent threat-model row). Model: sonnet (coder) for each lane.

**HITL Gate: OPEN** — first anchor for milestone 1 (S1: Pipeline guardrails and IAM hardening); the maintainer confirms S1 is the sprint to work from.

**Pointers:** roadmap `docs/roadmap.md`; sprint plan https://github.com/glunk-works/global-bootstrap/milestone/1
