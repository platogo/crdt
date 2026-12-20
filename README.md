# CRDT

Composable state-based CRDTs (Conflict-free Replicated Data Types) for Elixir, with no runtime dependencies.

A CRDT is a data structure that can be updated independently on several replicas and merged afterwards, in any order and any number of times, without conflicts. See [Wikipedia](https://en.wikipedia.org/wiki/Conflict-free_replicated_data_type) for the background.

This library has no processes, networking or persistence. A CRDT is a plain struct, and you decide how replicas are stored, sent and merged.

## Why this library

The library was written for a backend service that keeps per-user state in memory on several nodes at once. The state is a mix of counters, records that are created and ended (sessions), and configuration values, and it lives for tens of minutes. That use case shaped the design, and it is why the library may not fit others:

- **Composition.** Most state is a tree: a map of counters, sets and further maps. `AWORMap` stores any CRDT as a value, including other maps, so a whole structure merges with one `CRDT.merge/2`.
- **Whole-state replication.** Replicas exchange their full state. Updates are mostly counter increments, and counters are one integer per actor, so there is nothing to gain from deltas.
- **Short lifetimes.** There is no garbage collection of causal metadata or removed values. Metadata grows with the number of writes and actors, and the data is expected to be dropped before that matters. Use something else for data that lives for months.
- **Explicit actors.** Every write takes an actor argument. You choose the granularity, for example one actor per node or per process, and nothing depends on hidden node identity.
- **Plain data.** CRDTs are structs of maps and lists, so they can be sent between nodes with `:erlang.term_to_binary/1` or stored as they are.

## Installation

The package is not published on Hex. The `crdt` package there is an unrelated library. Add it as a Git dependency:

```elixir
def deps do
  [
    {:crdt, github: "platogo/crdt"}
  ]
end
```

## Usage

Every type implements the `CRDT` protocol: `CRDT.value/1` returns the plain Elixir value and `CRDT.merge/2` joins two replicas.

| Type | Use it for | Value |
|------|------------|-------|
| `CRDT.GCounter` | counters that only grow | integer |
| `CRDT.PNCounter` | counters that grow and shrink | integer |
| `CRDT.LWWRegister` | a single value where the latest write wins | the value |
| `CRDT.AWORSet` | sets where a concurrent add beats a remove | list |
| `CRDT.AWORMap` | maps from keys to other CRDTs | map of values |

### Counters

``` elixir
a = CRDT.GCounter.new() |> CRDT.GCounter.increment(:node_a, 5)
b = CRDT.GCounter.new() |> CRDT.GCounter.increment(:node_b, 3)
CRDT.value(CRDT.merge(a, b)) # => 8

CRDT.PNCounter.new()
|> CRDT.PNCounter.increment(:node_a, 5)
|> CRDT.PNCounter.decrement(:node_a, 2)
|> CRDT.value() # => 3
```

### Registers

``` elixir
old = CRDT.LWWRegister.new("old")
new = CRDT.LWWRegister.set(old, "new")
CRDT.value(CRDT.merge(old, new)) # => "new"
```

The latest timestamp wins, taken from `System.system_time/0`. Clock skew between nodes decides which write is the latest. Equal timestamps are broken by comparing the values, so merge gives the same result in any order.

### Sets

``` elixir
base = CRDT.AWORSet.new() |> CRDT.AWORSet.add(:node_a, "x")
removed = CRDT.AWORSet.remove(base, "x")
added = CRDT.AWORSet.add(base, :node_b, "x")
CRDT.value(CRDT.merge(removed, added)) # => ["x"]
```

A remove only affects the adds its replica has observed, so a concurrent add survives.

### Maps

``` elixir
player =
  CRDT.AWORMap.new()
  |> CRDT.AWORMap.put(:node_a, :score, CRDT.GCounter.new())
  |> CRDT.AWORMap.put(:node_a, :sessions, CRDT.AWORMap.new())

a = CRDT.AWORMap.update!(player, :node_a, :score, &CRDT.GCounter.increment(&1, :node_a, 10))
b = CRDT.AWORMap.update!(player, :node_b, :score, &CRDT.GCounter.increment(&1, :node_b, 5))

CRDT.value(CRDT.merge(a, b)) # => %{score: 15, sessions: %{}}
```

Values are merged with their own `merge`. Nested maps can be read and changed with `CRDT.Access.get_in/2`, `put_in/4` and `update_in/4`. `update/5` inserts a default for a missing key, `update!/4` raises a `KeyError`.

## Rules for using it

- **One writer per actor.** Two replicas must never write concurrently under the same actor, because their updates would get the same dot and be mistaken for one. Give each node, process or coordinator its own actor.
- **Removal hides, it does not reset.** `AWORMap.remove/2` hides a key but keeps its value, so that merging gives the same result in any order. If a replica that still holds the old value is merged after a re-add, the old state is merged into the new value. Use a fresh key if a value must start from zero.
- **Merge any way you like.** Merging is commutative, associative and idempotent, so duplicated, reordered and repeated merges are safe.

## How it works

`AWORSet` and `AWORMap` are built on two internal modules:

- `CRDT.DotContext` records which events a replica has seen. A version vector (`%{a: 3}` means all events of `a` up to version 3) is all it stores, because replicas exchange full states.
- `CRDT.DotKernel` maps dots, which are `{actor, version}` pairs, to values. Removing a value deletes its dot from the entries but not from the context, and the context then acts as a tombstone. When merging, a dot that is missing on one side but covered by its context was removed, and a dot the context has never seen is new.

`AWORSet.add/3` replaces the value's old dots with a fresh one. A concurrent remove has never seen that dot, so the add wins.

`AWORMap` keeps its keys in an `AWORSet` and its values in a plain map. Merging joins the key sets and merges the values of all keys, also hidden ones, which is what makes the result independent of the merge order.

## Testing

The merge laws of every type are checked with property tests ([StreamData](https://hex.pm/packages/stream_data)). The generators build states from random operation sequences on several actors, with replicas that diverge from a shared ancestor. Type-specific properties cover add-wins and observed-remove behavior and the compaction of `DotContext`. The examples in the module documentation run as doctests.

## Limitations

- Replicas always exchange their full state, see the possible extension below.

- `DotKernel.remove/2` scans all entries, which is fine for small and short-lived data.

## Possible extension: delta states

A delta-state CRDT lets each update return a small delta instead of the whole new state. The delta is itself a valid state of the same type, so the receiver merges it with the ordinary `merge/2`, and deltas can be batched, duplicated and reordered like full states.

It would pay off for large states that change in small steps and are replicated often, such as a map with thousands of keys where one key changes at a time, or replication over a slow or metered link. It would not help for counters, which are one integer per actor, or for small states.

The library had an unfinished `DeltaAWORSet` for this, which was removed. Adding it back needs mutators that return `{state, delta}`, and a dot cloud in `CRDT.DotContext`, because a receiver can get deltas out of order and then holds dots that are not contiguous with its version vector. Without deltas the version vector alone is enough.

## Further reading

- Bartosz Sypytkowski, [An introduction to state-based CRDTs](https://www.bartoszsypytkowski.com/the-state-of-a-state-based-crdts/)
- [CRDT and order theory](https://www.youtube.com/watch?v=OOlnp2bZVRs)
- Shapiro et al., [Conflict-free Replicated Data Types](https://inria.hal.science/hal-00932836/file/CRDTs_SSS-2011.pdf)

## License

The library is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
