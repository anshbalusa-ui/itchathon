# OnYou Founder Context

This folder is the shared founder and engineering context for OnYou. Read it before making product or architecture decisions so separate coding agents work from the same understanding.

## Read in this order

1. [Meeting context and product decisions](MEETING_CONTEXT.md) — product direction, meeting history, MVP boundary, current repository status, limitations, and unresolved decisions.
2. [Founder work split](WORK_SPLIT.md) — parallel ownership and concrete deliverables for Aashu and Ansh.
3. [Latest meeting transcript](MEETING_TRANSCRIPT_LATEST.md) — source transcript, preserved without editorial cleanup.

## Current MVP in one sentence

Prove one complete consumer journey: capture a real person's body with the helper-held LiDAR iPhone workflow, save and review that person's avatar, then show one real pattern-derived garment on that same avatar.

## Important repository baseline

The notes were prepared against `main` at `b3e0397eb6ac1ce8ab13b84e00a645e1a49a6e8c` on 2026-12-06. PRs #29–#35 were open drafts at that time; their code is not part of `main` unless separately merged.

## Instructions for coding agents

- Read the context and work split before changing code.
- Treat `main` as the current integrated baseline. Inspect branches and PRs before reusing their work.
- Keep the first proof narrow: one supported LiDAR device, one person, one supplied garment pattern, one size.
- Distinguish a visual preview from physical fit prediction. Do not claim size accuracy, pressure, or fit validation without real-world evidence.
- Do not replace a failed personal scan with a sample avatar or replace a missing pattern-derived garment with the existing photo-based illustrative shirt.
- Preserve existing local scan and avatar data.
- Mark assumptions and unverified results explicitly.
