// Tests `values` and `enumerate` (docs/spec.md §8).
//
// Plain test file: assertions run at the top level and trap on failure.
//
// 1. Correctness: on buffers built by `add n, delete d`, and on windows that
//    span both internal vectors (`old` and `new`), the iterators yield
//    exactly what the reference loop `while (i < end()) at(i)` yields.
// 2. The worked examples of the spec, exactly.
// 3. Modification during iteration: seeded random interleavings of `next`
//    with `add`, `delete`, `deleteTo` and `put`, checked against a shadow
//    model of the window and the rules of spec §3.

import SWB "../src/lib";
import Random "mo:core/Random";
import Nat "mo:core/Nat";
import List "mo:core/List";

type Buf = SWB.SlidingWindowBuffer<Nat>;

// Reference: the plain index loop over the current window.
func reference(buf : Buf) : [(Nat, Nat)] {
  let out = List.empty<(Nat, Nat)>();
  var i = buf.start();
  while (i < buf.end()) {
    out.add((i, buf.at(i)));
    i += 1;
  };
  out.toArray();
};

func collectEnumerate(buf : Buf) : [(Nat, Nat)] {
  let out = List.empty<(Nat, Nat)>();
  for (p in buf.enumerate()) out.add(p);
  out.toArray();
};

func collectValues(buf : Buf) : [Nat] {
  let out = List.empty<Nat>();
  for (x in buf.values()) out.add(x);
  out.toArray();
};

func checkAgainstReference(buf : Buf) {
  let ref = reference(buf);
  let en = collectEnumerate(buf);
  let va = collectValues(buf);
  assert en.size() == ref.size();
  assert va.size() == ref.size();
  var k = 0;
  while (k < ref.size()) {
    assert en[k].0 == ref[k].0 and en[k].1 == ref[k].1;
    assert va[k] == ref[k].1;
    k += 1;
  };
};

// A distinct value per index, so that a wrong index cannot go unnoticed.
func valueOf(i : Nat) : Nat = i * 7 + 3;

func filled(n : Nat) : Buf {
  let buf = SWB.empty<Nat>();
  var i = 0;
  while (i < n) {
    assert buf.add(valueOf(i)) == i;
    i += 1;
  };
  buf;
};

let rng = Random.seed(0x5eed);

// Deletion counts for a buffer of size n: always 0 and n, plus 6 seeded ones.
func deletionCounts(n : Nat) : [Nat] {
  let ds = List.fromArray<Nat>([0, n]);
  var k = 0;
  while (k < 6) {
    ds.add(rng.natRange(0, n + 1));
    k += 1;
  };
  ds.toArray();
};

func sqrtFloor(n : Nat) : Nat {
  var r = 0;
  while ((r + 1) * (r + 1) <= n) r += 1;
  r;
};

// --- 1. Correctness against the reference -----------------------------------

let sizes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 63, 64, 65, 127, 128, 129, 1000];

var spanning = 0; // number of checked windows that span `old` and `new`

for (n in sizes.values()) {
  for (d in deletionCounts(n).values()) {
    let buf = filled(n);
    buf.delete(d);
    checkAgainstReference(buf);

    // Windows spanning `old` and `new`: after a rotation (d > ⌊√n⌋ deletions
    // trigger one while `old` is empty), add more elements so that the
    // window covers the rest of `old` and a non-empty `new`.
    if (d > sqrtFloor(n) and d < n) {
      for (m in [1, 2, 64].values()) {
        let b2 = filled(n);
        b2.delete(d);
        var j = 0;
        while (j < m) {
          ignore b2.add(valueOf(n + j));
          j += 1;
        };
        switch (b2.old) {
          case (?_) {
            assert b2.end() > b2.i_new; // `new` is non-empty
            spanning += 1;
          };
          case null {};
        };
        checkAgainstReference(b2);
      };
    };
  };
};

// The construction must really reach windows that span both vectors.
assert spanning > 100;

// --- 2. Worked examples (spec §6) --------------------------------------------

do {
  // Example 1
  let buf = SWB.empty<Text>();
  for (t in ["a", "b", "c", "d"].values()) ignore buf.add(t);
  buf.delete(1);
  let v = buf.values();
  assert v.next() == ?"b";
  assert v.next() == ?"c";
  assert v.next() == ?"d";
  assert v.next() == null;
  assert v.next() == null;
  let e = buf.enumerate();
  assert e.next() == ?(1, "b");
  assert e.next() == ?(2, "c");
  assert e.next() == ?(3, "d");
  assert e.next() == null;
};

do {
  // Example 2: deletion skips forward, later additions are not visited
  let buf = SWB.empty<Text>();
  for (t in ["a", "b", "c", "d"].values()) ignore buf.add(t);
  buf.delete(1);
  let it = buf.values();
  assert it.next() == ?"b";
  assert buf.add("e") == 4;
  buf.deleteTo(3);
  assert it.next() == ?"d";
  assert it.next() == null;
};

do {
  // Example 3: put before the iterator reaches the index is visible
  let buf = SWB.empty<Text>();
  for (t in ["a", "b", "c", "d"].values()) ignore buf.add(t);
  let it = buf.values();
  buf.put(2, "z");
  assert it.next() == ?"a";
  assert it.next() == ?"b";
  assert it.next() == ?"z";
  assert it.next() == ?"d";
  assert it.next() == null;
};

do {
  // Example 4: deleteTo beyond e0 ends the iteration at once
  let buf = SWB.empty<Text>();
  for (t in ["a", "b", "c", "d"].values()) ignore buf.add(t);
  let it = buf.enumerate();
  ignore buf.add("e");
  buf.deleteTo(5);
  assert it.next() == null;
};

do {
  // Empty buffer, and an iterator created on an empty window
  let buf = SWB.empty<Nat>();
  assert buf.values().next() == null;
  assert buf.enumerate().next() == null;
  ignore buf.add(1);
  buf.delete(1);
  let it = buf.values();
  ignore buf.add(2);
  assert it.next() == null;
};

// --- 3. Modification during iteration -----------------------------------------

// Runs one seeded interleaving and checks every yield against the shadow model.
//
// Shadow model: `model[i]` is the expected value at absolute index i (the
// buffer never forgets indices, it only moves `start`), `mStart` the expected
// start. The iterator was created at (s0, e0). Rules (spec §3, §7): yielded
// indices strictly increase, each is ≥ the current start and < e0, and the
// value equals the current value at that index.
func interleaving(seed : Nat64, prefill : Nat, steps : Nat) : (Nat, Nat) {
  let r = Random.seed(seed);
  let buf = SWB.empty<Nat>();
  let model = List.empty<Nat>();
  func modelAdd(v : Nat) = model.add(v);
  var p = 0;
  while (p < prefill) {
    let v = valueOf(p);
    ignore buf.add(v);
    modelAdd(v);
    p += 1;
  };
  var mStart = 0;
  // start somewhere inside
  let d0 = r.natRange(0, prefill + 1);
  buf.delete(d0);
  mStart += d0;

  var s0 = buf.start();
  var e0 = buf.end();
  var it = buf.enumerate();
  // A `values` iterator in lockstep: it must yield the same elements.
  var vit = buf.values();
  var last : ?Nat = null;
  var yields = 0;
  var rotationsSeen = 0;
  var iterators = 1;
  var step = 0;
  while (step < steps) {
    step += 1;
    let hadOld = switch (buf.old) { case (?_) true; case null false };
    switch (r.natRange(0, 6)) {
      case (0 or 1) {
        // next
        let v = vit.next();
        switch (it.next()) {
          case (?(i, x)) {
            assert v == ?x;
            switch (last) { case (?l) assert i > l; case null {} };
            assert i >= mStart and i < e0;
            // No live element is skipped: i is exactly the next index.
            let expected = switch (last) {
              case (?l) Nat.max(l + 1, mStart);
              case null Nat.max(s0, mStart);
            };
            assert i == expected;
            assert i >= buf.start();
            assert x == model.at(i);
            last := ?i;
            yields += 1;
          };
          case null {
            assert v == null;
            // null only when nothing is left in [max(last+1, start), e0)
            let next = switch (last) {
              case (?l) Nat.max(l + 1, mStart);
              case null Nat.max(s0, mStart);
            };
            assert next >= e0;
            // Start a fresh iterator on the current window, so that every
            // run covers many iterators.
            s0 := buf.start();
            e0 := buf.end();
            it := buf.enumerate();
            vit := buf.values();
            last := null;
            iterators += 1;
          };
        };
      };
      case (2) {
        let v = 1_000_000 + step;
        assert buf.add(v) == model.size();
        modelAdd(v);
      };
      case (3) {
        let k = r.natRange(0, buf.size() + 1);
        buf.delete(k);
        mStart += k;
      };
      case (4) {
        // deleteTo anywhere in [start, end], including beyond e0
        let t = r.natRange(buf.start(), buf.end() + 1);
        buf.deleteTo(t);
        if (t > mStart) mStart := t;
      };
      case _ {
        if (buf.size() > 0) {
          let i = r.natRange(buf.start(), buf.end());
          let v = 2_000_000 + step;
          buf.put(i, v);
          model.put(i, v);
        };
      };
    };
    assert buf.start() == mStart;
    assert buf.end() == model.size();
    let hasOld = switch (buf.old) { case (?_) true; case null false };
    if (hasOld and not hadOld) rotationsSeen += 1;
  };
  assert iterators > 1;
  (yields, rotationsSeen);
};

var totalYields = 0;
var totalRotations = 0;
var s : Nat64 = 1;
while (s <= 20) {
  let (y, rot) = interleaving(s, 50 + Nat.fromNat64(s) * 10, 1_000);
  totalYields += y;
  totalRotations += rot;
  s += 1;
};
// The interleavings must exercise both yields and mid-iteration rotations.
assert totalYields > 200;
assert totalRotations > 0;
