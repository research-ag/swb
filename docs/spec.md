# SWB iterators: implementation spec

`swb` (mops package `swb`) is a sliding window buffer with random access by
absolute index. This document specifies iteration over the window:
`values` and `enumerate`. Today a caller has to write
`var i = buf.start(); while (i < buf.end()) { … buf.at(i) … }` by hand.

> **Owner decisions** are marked **[D1]**–**[D3]**, each with the proposed
> default. Accepting the spec accepts the defaults unless you say otherwise.

## 1. Overview

- **The range is fixed when the iterator is created.** An iterator visits
  the absolute indices `[start(), end())` as they were when it was created.
  Elements added later are not visited. `mo:core/List.values` is
  explicitly _not_ a snapshot and leaves interleaved modification
  unspecified ("This does not create a snapshot", List.mo). swb is
  stricter: it fixes the end at creation and specifies the behavior under
  `add`, `delete` and `put`. `List.keys` (`Nat.range(0, size)`) likewise
  reads the size once.
- **Deletion during iteration is safe.** If `delete`/`deleteTo` removes
  elements the iterator has not reached yet, the iterator skips forward to
  the new `start()`. It never returns a deleted element, never traps
  because of a deletion, and visits each index at most once.
- **`put` during iteration is visible.** An overwritten element that has
  not been visited yet is returned with its new value.
- **Per-element cost:** one `get` lookup, which is O(1), with no
  allocation for `values`. `get` returns `null` exactly when the element
  was deleted since the last call. Only then does `next` read `start()`.
  This is cheaper than reading `start()` on every call (§8, measured). A
  block-walking iterator is deferred (§10).

## 2. Constants

None. Indices are `Nat` absolute indices, as everywhere in swb.

## 3. Interface

```motoko
import Types "mo:core/Types";

module {
  // existing: empty, add, get, at, put, delete, deleteTo, start, end, size, isEmpty

  /// Iterator over the elements of the window, oldest first.
  public func values<X>(self : SlidingWindowBuffer<X>) : Types.Iter<X>;

  /// Iterator over `(index, element)` pairs of the window, oldest first;
  /// `index` is the absolute index (as used by `get`, `at`, `put`).
  public func enumerate<X>(self : SlidingWindowBuffer<X>) : Types.Iter<(Nat, X)>;
};

```

- Use `Types.Iter<X>` from `mo:core/Types`, as `mo:core/List` does. This
  pulls in no other core module. Return an `object { public func next() … }`,
  in core's style.
- **[D1] Name: `enumerate`, not `entries`.** In core, `(index, element)`
  iterators of sequences are `enumerate` (List, Array, VarArray, Iter),
  and `entries` is reserved for Map's `(key, value)`. swb's absolute index
  relates to `get` the same way List's index does. _Alternative:_ `entries`,
  with a doc note that the index works like a key.

**Preconditions and behavior:**

- Valid on any buffer, including an empty one: on an empty window, the
  first `next()` returns `null`.
- Let `e0 = end()` at creation, and let the cursor start at
  `i = start()`. `next()`:
  1. `if (i < start()) i := start()`, which skips anything deleted
     meanwhile.
  2. If `i >= e0`, return `null`. It returns `null` from then on, because
     `start()` never decreases.
  3. Otherwise `x = at(i)`. It cannot trap: `start() ≤ i < e0 ≤ end()`.
     Set `i += 1` and return `?x` (`values`) or `?(i_before, x)`
     (`enumerate`).
- Nothing traps. No undefined behavior.

## 4. State

The iterator closes over `self`, `var i : Nat` and `let e0 : Nat`. No
buffer field changes. `SlidingWindowBuffer<X>` is unchanged, so the
**stored state is not affected**: no migration, and the same stable
signature.

## 5. Algorithms

```
values(self):
  var i = start(self); let e0 = end(self)
  object { next() {
    if (i >= e0) return null
    switch (get(self, i)) {
      case (?x) { i += 1; ?x }
      case null {                       // deleted since the last call
        i := start(self); if (i >= e0) return null
        let x = at(self, i); i += 1; ?x } } } }

enumerate(self): same, returning ?(i_before, x)
```

This is equivalent to the three steps in §3. With `i < e0 ≤ end()`,
`get(i)` is `null` iff `i < start()`.

## 6. Worked examples

1. `add a,b,c,d` (indices 0–3); `delete(1)` → window [1,4) (no rotation:
   1 deleted ≤ limit 2). `values()` → b, c, d, null. `enumerate()` →
   (1,b), (2,c), (3,d), null.
2. Create `it = values()` on window [1,4). `it.next()` → b. `add e`
   (index 4). `deleteTo(3)`. `it.next()` → d (2 skipped). `it.next()` →
   null (e is not visited).
3. Create an iterator on [0,4) and `put(2, z)` before the iterator reaches
   index 2: it yields a, b, z, d.
4. Create an iterator on [0,4), `add e`, then `deleteTo(5)`, which goes past
   `e0`. `it.next()` → null immediately.

## 7. Invariants

- The indices yielded by `enumerate` are strictly increasing, lie within
  `[s0, e0)`, and are each `≥ start()` at the time of the `next` call.
- For a buffer that is not modified during iteration,
  `enumerate` = `[(i, at(i)) | i ∈ [start, end)]`.

There is no new structural state, so no `check()`. The checks in §8 play
that role, and they must catch planted bugs.

## 8. Tests and benchmarks

Plain top-level `assert`, as in `test/swb.test.mo`, with no new
dev-dependency. Seeded randomness: `mo:core/Random.seed(0x5eed)`.

- **Correctness** (`test/iter.test.mo`). Reference: the plain
  `while (i < end()) at(i)` loop.
  - For every n in 0…40 and in {63, 64, 65, 127, 128, 129, 1000}: add n
    elements. Then, for 8 deletion counts d (always 0 and n, the rest
    seeded from [0, n]), compare `values` and `enumerate` with the
    reference.
  - **Windows spanning `old` and `new`:** for each (n, d) with
    d > ⌊√n⌋ (a rotation happened), add m ∈ {1, 2, 64} more elements and
    compare again. Assert that the window really spans both parts.
    The record fields are public, so check `buf.old != null` and
    `buf.end() > buf.i_new` (`new` is non-empty) before comparing. The
    inner `Vector` module is private, so its `size()` is not reachable.
- **Modification during iteration**:
  - Shadow model: the expected `start`, `e0`, and a map index → value,
    updated alongside the buffer.
  - The §6 examples, exactly.
  - 1,000 seeded steps per run, over 20 seeds, each step one of:
    - `next`
    - `add`
    - `delete(k)` with k ∈ [0, size()]
    - `deleteTo(t)` with t ∈ [start(), end()], including t > e0
    - `put(i, v)` with i ∈ [start(), end())

    Check every yield against the §3 rules and the shadow model. Include
    runs where a rotation is triggered mid-iteration.

  - **Planted bugs** (local only, not committed, reported in the PR): the
    suite must fail (a) without step 1 (skip-to-start) and (b) when
    reading `end()` live instead of `e0`.
- **Allocation** (`test/allocation.test.mo`, `// @testmode wasi`): use
  the harness from `research-ag/prng/test/allocation.test.mo`
  (`Prim.rts_total_allocation()` delta, a warm-up call, a self-check that
  an empty function measures 0 and `Prim.Array_init<Nat>(8, 0)` measures
  > 0), written with plain asserts.
  - Create `it = buf.values()` outside the measurement and call one
    warm-up `it.next()`. Then 1,000 further `it.next()` calls on `Nat`
    elements < 2^30 must allocate **0 B**.
  - `enumerate` is print-only: it allocates one tuple per element. Report
    the bytes per element in the PR, with no assert.
- **Traps:** none to test (§3).
- **Upgrade, [D3]:** a scratch actor `actor { stable var b = SWB.empty<Nat>() }`,
  compiled with `moc --stable-types` against the 2.0.1 and the new
  `lib.mo`. The diff must be empty. It is not committed; the PR states the
  result.
- **Benchmarks, [D2]:** two new rows, `values` and `at loop`, in
  `bench/swb_vs_list.bench.mo`, with cols `swb` / `List` unchanged.
  - Both rows use their own 1,000,000-element prefilled buffers, not
    `swbDel`/`listDel`, which the `delete` row mutates.
  - `values` creates the iterator and makes 1,000 `next()` calls from the
    window start.
  - `at loop` makes 1,000 `at` calls over the same indices.
  - Report instructions on the 64-bit heap (toolchain moc) in the PR, with
    the toolchain line. `values` within 10% of `at loop` is a reported
    target, not a merge gate. Missing it is the trigger for the §9
    block-walking iterator.

## 9. Docs and scope

- **In this PR:** `///` doc comments on both functions; README (API list
  and the bench rows); `CHANGELOG.md` with a `## Unreleased` entry
  ("Added `values`, `enumerate`"). The new files must pass the CI
  prettier check (prettier-plugin-motoko, the repo's current formatter).
- **Version:** additions bump the minor at ≥ 1.0, so the next release is
  **2.1.0**. The release itself is a separate `Release 2.1.0` PR.

## 10. Not in this version

- **`keys()`:** the keys are just `Nat.range(start(), end())`. Add it only
  if callers ask.
- **`valuesFrom(i)` / reverse iteration:** no current caller.
- **A block-walking iterator:** only if the §8 target is missed.
- **Toolchain and CI modernisation** (moc 2, mo-fmt, committed `mops.lock`,
  `--locked` CI): this is maintenance and goes in a separate PR
  (`motoko-mops-package-maintenance`).
