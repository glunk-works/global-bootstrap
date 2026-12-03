# Next steps

**Now:** S3 (Docs truth-up: threat model and decisions), `implementing`. Every S3 task has merged; the sprint close is next.

**Just done:**
- S3 lanes merged: #55 (#155, c53e4d3), #138 (#156, 982d281), #7 (#157, e8fe1ec; GB-D13 records the phased move to the S3 state lock file), #67 (#158, fa26be0), #159 (#161, 1fb5c3e), #118 (#162, b27e764), #73 (#164, 7411ff2), #102 (#165, 291a7bd). Lanes cleaned up.
- #118's scope was narrowed after the maintainer deleted the ECS service-linked role. #162 drops the `removed` block. At the next `scripts/apply.ps1` run, answer anything but `yes` if its plan shows any action on `aws_iam_service_linked_role.ecs` (AWS re-created the role); its PR description has the full note.
- Plan-sprint pass, all live, nothing staged: findings #143, #145, #150, #151 and #153 were closed. #159 was filed and placed in S3 (now merged), and #160 (OpenTofu checksum pin, tofu wrapper off) in S4 after #152. #71, #107 and #132 stay unmilestoned. #106 and #107 were reworded to GB-D13's phases. Milestone 3 and 4 build orders were edited through `milestone-desc.sh` (live ok).
- Issue descriptions for #7, #55, #73, #118 and #138 gained maintainer scope sections before their specs were redrafted. The #7 and #73 changes keep the public record to the change and its conditions, never a weakness.
- Critic pass: none by this session (it wrote no code diff of its own; each lane ran its own critic gate).

**Next:** Mark S3 done in `docs/roadmap.md` as its own docs PR: add the sprint list entry with closing commit 291a7bd, and refresh the roadmap's Next action section. Once the maintainer merges it, run `/way-of-working:archive-sprint`, then `/way-of-working:retro`. Model: opus (architect).

**HITL Gate: NONE OPEN** — next gate: the maintainer merges the roadmap PR marking S3 done, before archive-sprint

**Pointers:** roadmap `docs/roadmap.md`; sprint plan https://github.com/glunk-works/global-bootstrap/milestone/3
