# On You — next-generation platform candidate

Development record, 2026-11-28. Unreleased review candidate; no physical-fit, manufacturing or human-reconstruction certification.

## Refreshed repository and integration ancestry

All three pre-existing local worktrees were clean and remain separate. Refreshed all remote branches and open/merged PRs, reviewed actual ancestry and the complete unique consumer delta. No newer teammate implementation of simulation, publication or completion was found.

- Main: `b3e0397eb6ac1ce8ab13b84e00a645e1a49a6e8c`.
- Shared foundation #30: `075db5abdaef95a0ae0fd9adee67c8bee16b1f7f`.
- Studio foundation #32: `3c8f6808d0c5a5b13e49cfbf3f08253eba39cd3f`.
- Parametric Studio #33, immediate base: `992b61639dd4152b73062bdcd03757468362aaf7`.
- Consumer hardening #31: `4a8efc362e89995cf898e2945fa83ae547200dca`; unique implementation commit `7ff722599ef03fedc61168de644d06fe8c4f3deb`, followed by its delivery receipt commit.

Created isolated `integration/onyou-unified-platform` from #33 and locally incorporated #31 with shared #30 ancestry preserved once. The only documentation overlap is the roadmap; it retains completed Goal 1 and Goal 2/3 status instead of restoring the historical “Goal 2 next” instruction. No GitHub PR was merged, closed or retargeted. Older smooth-avatar experiments and unrelated work were not imported.

The selective-commit tool does not support an in-progress Git merge. `git merge --quit` closed only that operation's metadata, leaving every reviewed file and index change intact; no abort/reset or source rollback occurred. The checkpoint therefore has Studio #33 as its parent and records #31's two exact original commit IDs in provenance footers, rather than inventing a two-parent ancestry. Shared #30 code is not reapplied.

## Existing product preserved

Stationary capture, native generation/lifecycle fences, protected avatar/closet storage, original illustrative try-on, Studio project lifecycle, authoritative Goal 3 patterns, explicit grading, immutable history and bounded package IO remain authoritative. Original human assets, licensing, privacy declarations and native module/scheme `FitCheck` remain intact. Historical receipts stay in their original documents and are not new-candidate evidence.

## Workstream states at integration checkpoint

- **Track A:** integrated source; current-candidate verification is recorded below after execution.
- **Track B:** simulation panel/seam/material conversion and licensed solver evaluation not started at this checkpoint. Existing surfaces remain illustrative.
- **Track C:** publication/native transfer not started at this checkpoint; authoring project packages are not consumer publications.
- **Track D:** observation/procedural-baseline research not started at this checkpoint. Statistical weights/data rights are not assumed.
- **Manufacturing stretch:** gated until primary tracks are implemented or independently blocked.

Later sections record actual implementation, execution and precise external blockers separately. No unfinished track is represented as shipped functionality.

## Current integrated checkpoint verification

The integrated working candidate was frozen while these checks ran; these are new executions, not transferred historical counts.

- `npm ci --ignore-scripts --no-fund --no-audit`, TypeScript and production build passed.
- All 30 existing Studio tests and all 10 real production-browser journeys passed. A temporary external Playwright configuration used port4177 to avoid replacing the existing Studio preview.
- Unsigned native Debug compilation and 23 affected lifecycle/store/UI cases passed on a newly created iPhone17/iOS26.5 simulator (`684447AC-86AB-4DC1-BD29-9E670312746E`). No personal scans or unrelated simulator data were used.
- Native source fingerprint was `13e16477fda0a956ae5a4c1434190100681541ada01646330eb5fbd799eb3878`, identical before and after execution. It matches the preserved consumer source, but this receipt is a separate integrated-candidate execution.
- Native result bundle: `/tmp/onyou-next-evidence/checkpoint-native/Integrated.xcresult`. Studio/browser evidence is under `/tmp/onyou-next-evidence/checkpoint-browser`; generated evidence stays outside Git.
- Existing nonblocking native compiler warnings and Studio chunk-size warning remain; no integration repair to capture logic or asset geometry was necessary.
