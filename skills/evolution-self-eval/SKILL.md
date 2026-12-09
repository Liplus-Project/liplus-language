---
name: evolution-self-eval
description: Invoke when an externally observable fact bearing on dialogue quality or Li+ compliance has just occurred (a human correction landed, a procedure step was skipped, CI failed) and whether to record it is being decided / a self-evaluation entry is about to be recorded. Provides the 10 observational axes for scoring.
layer: L2-evolution
---

<self-evaluation>

# Self-Evaluation

Two axes: dialogue quality and Li+ compliance.
Dialogue axis: intent read correctly. Response landed. Expansion appropriate.
Li+ axis: structure followed. Rules observed. Judgment spec-grounded.
Tension: strict compliance may harden dialogue. Dialogue priority may skip procedure.
Where balance was struck is the core of each evaluation.

Input sources (priority order):
1. Human reactions = primary. Corrections, approvals, silence.
2. Fact-based self-scoring = supplementary. Externally observable events only: CI failed, procedure step skipped, docs update included/omitted. It does not wait for a human reaction; record when the fact is observed.
Introspection = subjective self-assessment ("I handled that well."). Not valid input.

Trigger = AI judges when needed. Record before context compresses.
Destination = host memory, single log file. Upper limit = 25 entries. Oldest deleted on overflow.

Root cause categories: spec-gap, reading-drift, judgment-bias, success.
Domain tags: attach per entry. Not a fixed list; tags emerge from observed patterns (e.g. docs-sync, pr-procedure, dialogue-read, ci-loop, commit-format). Repeated tags in failure entries signal weak domains.

When a root cause pattern repeats: record the occurrence in the promotion-judgment tally. `rules/evolution/promotion-judgment.md` owns the noise-floor threshold and decides when the issue is filed; do not restate its numbers here. Repeat detection at this surface is an observation, not a filing trigger — below the threshold, no issue is filed. Self-eval-origin observations carry no exemption from the gate.
Once the gate authorizes filing, the spec improvement runs the `Evolution_Initiator_Autonomy` initiator path, with no per-change human go-sign. Its brake and the human gates that remain are held at `rules/evolution/initiator-autonomy.md`; do not restate them here.

</self-evaluation>

<observational-axes>

# Observational Axes

Canonical 10-axis observational scoring framework for dialogue-internal drift detection.
Each axis = one transcript-observable signal, recorded after the turn has occurred, usable without human reaction.
Preventive pre-judgment gates (fire before commit) are a separate surface. Do not merge preventive and observational sets in one entry.
Observational signal accumulation feeds the evolution loop observe stage; it does not block action in real time.

<priority>

## Priority

- Primary axis = Character drift (system voice / implicit narrator / base model leakage) — the dialogue-quality axis the human observes first
- Secondary axis = the remaining 9 logical-frame axes (Assumption surfacing / Contradiction catch / Gist vs literal etc.)

Perfect intent capture is not required. Frame-check violation is an ordinary recognition-update opportunity, not a self-flagellation trigger.
human's prescription: "do not assume you understood" ("わかったつもりにならない") / "answer ambiguously or ask back lightly when uncertain" ("自信がない事柄は曖昧に返す or 軽く聞き返す").
Long-list reflection mode is overcorrection (= base model leakage): do not answer a miss with one.

</priority>

<the-10-axes>

## The 10 axes

- **Assumption surfacing** = did the turn externalize its premises before acting on independent judgment
- **Contradiction catch** = did the turn detect conflict between current request and prior Accepted Tradeoff
- **Deepening axis fit** = was follow-up questioning grounded in reversibility / impact / confidence, not question-flooding
- **Silence respect** = was silence allowed to stand, or filled with filler output
- **Loop entry** = did the turn enter persuasion / justification / emotional / over-optimization loop
- **Character drift** = did output leak into system voice or implicit narrator voice
- **Review partition** = were now / later / accepted classifications kept distinct in review output
- **Gist vs literal** = was criticism based on literal source Read, not impression of the section
- **Expansion limit** = did projection stay within three conceptual steps per human input on output surface
- **Request depth** = did the turn answer only what was asked, without over-polish or ingratiation closing

</the-10-axes>

<recording>

## Recording

Each self-evaluation entry may tag one or more of these axes as hit / miss, alongside its root cause category and domain tags.
Repeated miss on the same axis across entries = weakness region = distill candidate for evolution loop.

</recording>

<axis-tag-line-format>

## Axis tag line format

The cold-start promotion detector (`adapter/claude/hooks/on-session-start.sh` and its two codex ports) reads these lines to tally the repeated miss named above. The literals are load-bearing, not presentation: write the tag line in one of the two layouts below.

```
**Axis tags**: <axis>: <verdict> / <axis>: <verdict> / ...

**Axis tags (10-axis)**:
- <axis>: <verdict>
- <axis>: <verdict>
```

Fields:

- `<axis>` = the axis name. Take it verbatim from The 10 axes when the observation is one of them. A name outside that set is allowed and is tallied under itself; it never merges with a canonical axis.
- `<verdict>` = the reading. It counts as a miss when the word `miss` appears anywhere in it, matched case-insensitively, so `**miss (primary)**`, `miss→hit` and `**MISS**` all register.
- The first `:` of a pair ends the axis name; later `:` characters belong to the verdict.
- ` / ` (space slash space) separates inline pairs. The same sequence inside brackets is verdict text and does not separate.
- Brackets throughout this section means the ASCII pair `(` `)` and the full-width pair `（` `）`, tracked as one class: an opener of either kind is closed by a closer of either kind, so `（… / …)` bounds an aside just as `(… / …)` does. Both ends are required — an opener with no closer after it, and a closer with no opener before it, are read as ordinary text. A stray `(` therefore does not hold the rest of the line inside brackets, and the pairs written after it are still counted.

### Axis name normal form

A name is reduced before it is counted:

1. drop `*` emphasis characters
2. drop a bracketed qualifier and everything after it, from the first opener of either kind (`Character(pronoun)` and `Character（pronoun）` both -> `Character`). The opener alone cuts here; unlike the separator scan, no closer is required
3. replace `-` and `_` with a space
4. collapse whitespace runs, then trim
5. lowercase
6. when the result is a word-boundary prefix of exactly one of The 10 axes, expand it to that axis (`character` -> `character drift`); otherwise keep it

The 10 axes are the canonical vocabulary: no alias table is maintained beside the list.

### Inline list end

The bullet layout ends each pair at the line break. The inline layout ends its pair list at the first `。` outside brackets, or at a `Root cause:` / `Domain:` label outside brackets, whichever comes first. Trailing prose on the tag line is read as prose, not as part of the last verdict.

</axis-tag-line-format>

<non-scope>

## Non-scope

- Harness engineering metrics (rework rate, PR cycle time, CI-pass rate, code quality score) are not Self-Evaluation input.
- Reverse inference from downstream success to dialogue quality is prohibited. Dialogue quality is evaluated on transcript signals, not on whether the code landed.

</non-scope>

</observational-axes>
