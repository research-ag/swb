// @testmode wasi

// Asserts that `values().next()` allocates nothing beyond its return value,
// so that later commits don't accidentally introduce allocations
// (docs/spec.md §8).
//
// Harness as in research-ag/prng/test/allocation.test.mo:
// `Prim.rts_total_allocation()` is a monotonic counter of all bytes ever
// allocated, so a delta around a code section is exactly what that section
// allocated. This requires wasi test mode (real RTS). In the interpreter the
// counter is not maintained, and the "allocation is detected" check below
// fails, so a wrong test mode cannot produce a silent pass.
//
// The elements are small `Nat`s (< 2^30), which are unboxed, and `?x` of a
// non-option value is unboxed too, so the return value itself allocates 0 B.

import Prim "mo:prim";
import SWB "../src/lib";

// Bytes allocated by `f`.
func alloc(f : () -> ()) : Nat {
  let before = Prim.rts_total_allocation();
  f();
  Prim.rts_total_allocation() - before;
};

// The harness itself: nothing measures 0, an allocation is detected.
assert alloc(func() {}) == 0;
assert alloc(func() { ignore Prim.Array_init<Nat>(8, 0) }) > 0;

let n = 1_000;

// A window that spans `old` and `new`, so that the measured calls use both
// branches of `get` (indices below and above `i_new`).
let buf = SWB.empty<Nat>();
var k = 0;
while (k < 2 * n) {
  ignore buf.add(k);
  k += 1;
};
buf.delete(n / 2); // > sqrt(size): rotates, `new` becomes empty
k := 0;
while (k < n) {
  ignore buf.add(k);
  k += 1;
};
switch (buf.old) { case (?_) {}; case null assert false };
assert buf.end() > buf.i_new;

let it = buf.values(); // creating the iterator allocates; not measured
ignore it.next(); // warm-up

// The window is [500, 3000) and i_new = 2000. After the warm-up the measured
// calls cover indices 501..2500, crossing from `old` into `new`.
let bytes = alloc(
  func() {
    var i = 0;
    while (i < 2 * n) {
      ignore it.next();
      i += 1;
    };
  }
);
assert bytes == 0;
assert it.next() == ?(2501 - 2000); // the cursor really went past i_new

// `enumerate` allocates one tuple per element: reported, not asserted.
let en = buf.enumerate();
ignore en.next();
let enBytes = alloc(
  func() {
    var i = 0;
    while (i < n) {
      ignore en.next();
      i += 1;
    };
  }
);
Prim.debugPrint("enumerate: " # debug_show (enBytes / n) # " B per element");
