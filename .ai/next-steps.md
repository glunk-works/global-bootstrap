# Next steps

**Now:** S4 (Lock-file and CI checks), `implementing`, anchored on milestone 4 (first anchor, gate open below).

**Just done:**
- S3 closed: roadmap marked done in #167 (9e4ab74), archived (snapshot `.ai/archive/S3-next-steps.md`), milestone 3 closed with 0 open issues. Retro: one feedback memory written; nothing filed.
- #168 filed to track the deferred live check from #162: at the next `scripts/apply.ps1` run, answer anything but `yes` if the plan shows any action on `aws_iam_service_linked_role.ecs`.
- Plan-sprint pass, all live, nothing staged (no sync PR of its own; folded into this handoff): findings #71 and #163 kept as tasks. #163 placed in S4 as build-order step 6, depends_on #123 (`milestone-desc.sh` live ok). #71, #107, #132 and #168 stay unmilestoned. Triage comments posted on #163 and #168.
- Critic pass: none by this session (no code diff).

**Next:** task #123 — start S4 from milestone 4: hand the first wave of spec commands (#123, #124, #106, each depends_on none) as one wowl -Spec run per issue, review each spec report, then start lanes in build order. Model: opus (architect).

**HITL Gate: OPEN** — first anchor for milestone 4: confirm S4 works from milestone 4 and its build order (#123, #124, #106, #152, #160, #163) before lanes start

**Pointers:** roadmap `docs/roadmap.md`; sprint plan https://github.com/glunk-works/global-bootstrap/milestone/4
