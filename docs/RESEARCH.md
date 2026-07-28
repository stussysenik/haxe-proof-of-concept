# Research

One entry per question that touched the IR contract, the generator, or a seam.
Each entry: the claim we were about to make, the primary sources, what they
actually establish, and **where they disagree with us.** An entry that only
confirms is an entry that was not done. `docs/DECISIONS.md` cites these rather
than restating them. See `CLAUDE.md` § *Check the literature before inventing a
protocol*.

---

## 1. Generation: constrained decoding, repair loops, and small DSLs

*Asked 2026-07-28, to ground the combinator layer recorded in `docs/DECISIONS.md`
and to check the rationale written into the header of `scripts/gen.mjs`.*
**Status: verified.** All sources below were fetched, not recalled.

### 1a. Our stated reason for rejecting constrained decoding is half false

`scripts/gen.mjs` says we chose JSON mode + our own validator because *"the IR is
recursive (a frame contains frames) and constrained decoders cannot express
recursion."* The literature refutes the general form of that claim.

- Ugare et al., **SynCode: LLM Generation with Grammar Augmentation**, arXiv:2403.01632
  — <https://arxiv.org/abs/2403.01632>
- Dong et al., **XGrammar**, MLSys 2025, arXiv:2411.15100 — executes a byte-level
  **pushdown automaton**, the machine class that exists to do recursion.
- llama.cpp `grammars/json.gbnf` — ships a *mutually recursive* grammar verbatim
  (`value ::= object | array | …`, `object ::= "{" … value …`).
- Willard & Louf, **Efficient Guided Generation for LLMs** (Outlines),
  arXiv:2307.09702 — <https://arxiv.org/abs/2307.09702>

A frame-containing-frames document is a textbook context-free grammar; CFG-based
decoders handle it by construction. **What is true is narrower:** the *regex/FSM*
lineage cannot — Outlines' `build_regex_from_schema` raises `NotImplementedError`
on recursive schemas, because finite automata provably cannot count nesting — and
JSON **Schema** mode is depth-capped and `$ref`-fragile (OpenAI Structured Outputs
supports recursion but bounds nesting at 10 levels; llama.cpp's schema converter
documents nested `$ref`s as broken). We generalised a tooling limitation into a
theory limitation.

**Correction owed:** the comment in `scripts/gen.mjs` should say *JSON-Schema mode
is depth-capped and `$ref`-fragile; CFG mode is not* — not that recursion is
inexpressible.

### 1b. The better argument for our design, which we did not make

Constraining generation has a measured quality cost independent of recursion:

- Park et al., **Grammar-Aligned Decoding**, NeurIPS 2024 — arXiv:2405.21047 —
  proves greedy per-token masking **distorts the distribution**: output is
  grammatical, but its likelihood is no longer proportional to the model's, and is
  therefore low-quality. Their ASAp corrects it; it is not in mainstream serving.
- Tam et al., **Let Me Speak Freely?**, EMNLP 2024 Industry —
  <https://aclanthology.org/2024.emnlp-industry.91/> — measures a significant
  decline in reasoning under format restriction, worsening as constraints tighten.

This is the real defence of validate-and-repair, and it **also applies to the
combinator layer** if we implement it by masking. Combinators shrink the output
space at the prompt level; they do not require a masked decoder, and buying one
would import this cost to solve a problem the validator already solves.

### 1c. Repair loops work because of the validator, not the loop — and five attempts is folklore

- Olausson et al., **Is Self-Repair a Silver Bullet for Code Generation?**, ICLR
  2024 — <https://arxiv.org/abs/2306.09896> — once repair cost is counted, gains
  are "often modest, vary a lot between subsets, and are sometimes not present at
  all." The bottleneck is *feedback quality*; a stronger critic produces the gains.
- Chen et al., **Teaching LLMs to Self-Debug**, ICLR 2024 —
  <https://arxiv.org/abs/2304.05128> — external executable feedback gains up to
  ~12% where unit tests exist, ~2–3% without.
- Huang et al., **LLMs Cannot Self-Correct Reasoning Yet**, ICLR 2024 —
  <https://arxiv.org/abs/2310.01798> — *intrinsic* self-correction with no external
  signal degrades accuracy.
- Gou et al., **CRITIC**, ICLR 2024 — <https://arxiv.org/abs/2305.11738>.

**Confirms:** `tools/Check.hx` returning a pathed `(path, reason)` from the real
parser is precisely the external verifier this literature credits. Our loop is
well-founded for the right reason.
**Contradicts:** `ATTEMPTS = 5` is unpriced folk practice. No paper in this set
demonstrates five productive rounds; the cost-adjusted framing implies **1–2
repairs, then resample from scratch**, because independent samples often beat
further repair on the same transcript.

### 1d. Small DSL over verbose JSON: supported, with a real counterweight

- Wang et al., **Grammar Prompting for Domain-Specific Language Generation with
  LLMs**, NeurIPS 2023 — <https://arxiv.org/abs/2305.19234>. The model first
  predicts a minimal specialised BNF, then generates under it. Competitive on
  SMCalFlow, Overnight, GeoQuery, PDDL, SMILES. Note this is **prompting, not
  masking** — a middle path our design ignores: hand the model the combinator
  grammar, let it emit under it, keep the validator.
- Joel et al., **A Survey on LLM-based Code Generation for Low-Resource and
  Domain-Specific Programming Languages**, arXiv:2410.03981 (TOSEM 2025) — LLMs are
  systematically *worse* on languages poorly represented in training data.

**The sharpest objection to the combinator plan:** an invented `list()/board()/
form()` vocabulary is by definition **zero-resource**, while the model's prior over
JSON UI trees is enormous. Shrinking the output space and moving off-distribution
are opposite forces, and the survey says the second is real. Grammar prompting
appears to work partly *because* it re-supplies the missing grammar in context —
which is the same move `gen.mjs` already makes by handing over `docs/IR.md`
verbatim. So the combinator layer should be introduced **as an in-context grammar
plus a deterministic expander**, and measured against the existing free-form path
rather than assumed to beat it.

**Unverified, do not lean on:** *Anka: A DSL for Reliable LLM Code Generation*,
arXiv:2512.23214 — un-peer-reviewed preprint reporting 100% vs 60% success on
multi-step pipelines. Directionally supportive; not evidence.
**Gap:** no peer-reviewed study of UI-tree IR generation specifically was found.

---

## 2. Combinator libraries, library learning, and macro expansion — **UNFINISHED**

*Asked 2026-07-28. The agent was terminated by an account spend limit before
returning findings. Nothing here is sourced; do not cite this section.*

The questions still open, kept so the next session does not have to re-derive them:

- **Combinator algebras as method.** Hudak on domain-specific embedded languages;
  Peyton Jones, Eber & Seward, *Composing contracts: an adventure in financial
  engineering* (ICFP 2000) — a tiny combinator algebra for financial instruments,
  directly relevant because our next fixtures are financial; Elliott & Hudak,
  *Functional Reactive Animation* (ICFP 1997); Elliott on denotational design.
  What does compositionality concretely buy over an ad-hoc feature list?
- **Does raising the abstraction level shrink the search?** Solar-Lezama's SKETCH
  (a human supplies the skeleton, the synthesiser fills holes — the same division
  of labour we are proposing between the model and the expander); Ellis et al.,
  *DreamCoder* (2021) wake-sleep **library learning**. Critically: the documented
  **limits** — expressiveness ceiling, library bias, inability to produce what the
  library did not anticipate. This is the argument for keeping the raw-IR escape
  hatch, and it needs evidence.
- **The threat to "expand at author time, never persist."** Racket's *Languages as
  Libraries* (PLDI 2011) and the hygienic-expansion literature on error messages
  pointing at expanded code and loss of source fidelity. Our rule means a canvas
  reopening a generated file sees only expanded IR and **cannot re-edit at the
  composite level**. What do source maps / origin tracking / projectional editing
  say about that exact problem?

## 3. Design tokens, derived values, structure editing — **UNFINISHED**

*Asked 2026-07-28. Terminated by the same spend limit. Nothing here is sourced.*

- **Theming.** The W3C Design Tokens Community Group format spec (status, `$type`/
  `$value`, aliasing, composite tokens); how Primer, Carbon, Radix, Material 3 and
  Lightning separate **primitive palette** from **semantic role**. Our theme is
  *one* flat level (role → literal style) where every shipped system uses at least
  two — what does one level cost us? Plus the concrete question the theme-corpus
  decision depends on: **what licences actually govern redistributing the token
  values** of Radix, Tailwind, Primer, Carbon, Material in a commercial product.
- **Derived values.** Self-adjusting computation (Acar); Adapton (PLDI 2014); Jane
  Street's Incremental; differential dataflow. Is "a fixed set of aggregates plus a
  predicate" a recognised sweet spot (cf. selection + aggregation in relational
  algebra), and what is the documented slippery slope from one predicate to a full
  expression language? Spreadsheet-formula design work is relevant.
- **Structure editing.** JetBrains MPS; Hazel (Omar, Hammer et al.) on typed holes
  and live functional programming; the usability critiques of projectional editors.

**To resume:** re-run these two reviews once the spend limit resets. The prompts
that produced entry 1 are the model — demand contradictions, not confirmation.
