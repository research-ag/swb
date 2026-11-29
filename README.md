[![mops](https://oknww-riaaa-aaaam-qaf6a-cai.raw.ic0.app/badge/mops/swb)](https://mops.one/swb)
[![documentation](https://oknww-riaaa-aaaam-qaf6a-cai.raw.ic0.app/badge/documentation/swb)](https://mops.one/swb/docs)

# Sliding window buffer for Motoko

## Overview

The package provides a buffer with random access to its elements by index like an array.
The buffer can dynamically grow at the end (where the high indices are) by appending new elements
and it can shrink at the beginning (where the low indices are) by deleting elements.
When deletion happens then the indices are not re-calculated or "shifted" back to start at 0 again.
Instead, they remain unchanged which makes the data structure a sliding window into a virtual ever-growing buffer.

### Links

The package is published on [MOPS](https://mops.one/swb) and [GitHub](https://github.com/research-ag/swb).
Please refer to the README on GitHub where it renders properly with formulas and tables.

The API documentation can be found [here](https://mops.one/swb/docs/lib) on Mops.

For updates, help, questions, feedback and other requests related to this package join us on:

- [OpenChat group](https://oc.app/2zyqk-iqaaa-aaaar-anmra-cai)
- [Twitter](https://twitter.com/mr_research_ag)
- [Dfinity forum](https://forum.dfinity.org/)

### Motivation

The data structure was written to use it as a base for sliding window protocols for inter-canister communication.

### Interface

- `empty()` creates a buffer. `add(x)` appends and returns the element's absolute index.
- `get(i)` / `at(i)` read by absolute index (`get` returns `null` outside the window, `at` traps). `put(i, x)` overwrites.
- `delete(n)` / `deleteTo(i)` delete from the start of the window.
- `start()`, `end()`, `size()` and `isEmpty()` describe the window `[start, end)`.
- `values()` / `enumerate()` iterate over the window, oldest first (`enumerate` yields `(index, element)`).

See the [API documentation](https://mops.one/swb/docs/lib) for details.

## Usage

### Install with mops

You need `mops` installed. In your project directory run:

```
mops add swb
```

In the Motoko source file import the package as:

```motoko
import SWB "mo:swb";

```

### Example

```motoko
import SWB "mo:swb";

let buf = SWB.empty<Text>();
ignore buf.add("a");
ignore buf.add("b");
ignore buf.add("c");

assert buf.get(0) == ?"a";
assert buf.get(1) == ?"b";
assert buf.start() == 0;
assert buf.end() == 3;
assert buf.size() == 3;

buf.deleteTo(1);
assert buf.get(0) == null;
assert buf.get(1) == ?"b";
assert buf.start() == 1;
assert buf.end() == 3;
assert buf.size() == 2;

// iterate over the window, oldest first
for ((i, x) in buf.enumerate()) {
  assert buf.get(i) == ?x;
};
let it = buf.values();
assert it.next() == ?"b";
assert it.next() == ?"c";
assert it.next() == null;

```

### Build & test

We need up-to-date versions of `node` and `mops` installed.
Then run:

```
git clone git@github.com:research-ag/swb.git
mops install
mops test
```

To run with a specific version of `moc` you can edit `mops.toml`.

## Benchmark

Per-operation instruction counts for `add`, `delete`, `get`, `at` and iteration with `values` (compared to `mo:core/List`) are produced by `mops bench`. See [bench/swb_vs_list.bench.mo](https://github.com/research-ag/swb/blob/main/bench/swb_vs_list.bench.mo).

## Development

### Formatting

To format the code, run:

```bash
npx -y prettier --plugin prettier-plugin-motoko --write '**/*.{mo,json,md}'
```

## Copyright

MR Research AG, 2023-26

## Authors

Main author: Timo Hanke (timohanke)

Contributors: Andy Gura (andygura), Andrii Stepanov (AStepanov25)

## License

Apache-2.0
