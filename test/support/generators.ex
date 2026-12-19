defmodule CRDT.Generators do
  @moduledoc """
  StreamData generators for CRDT states.

  States are never built field by field. Each generator draws a list of
  operations and applies them through the public API, so only states that can
  occur in practice are produced.

  `replicas/2` models real replication: all replicas start from one shared
  ancestor and then diverge, each applying operations under its own actor.
  """

  import StreamData
  import ExUnitProperties, only: [gen: 2]

  @actors [:a, :b, :c]
  @keys [:k1, :k2, :k3]
  @elements [1, 2, 3, 4]
  @max_version 8

  @doc "The actors used by all generators."
  def actors, do: @actors

  @doc """
  Generates `n` diverged replicas of one type as a tuple.

  `type` is one of `:g_counter`, `:pn_counter`, `:lww_register`, `:aw_or_set`,
  `:aw_or_map`. The ancestor is built from operations of all actors, and
  replica `i` then applies further operations under actor `Enum.at(actors, i)`
  only, so no two replicas ever write with the same actor after the split.
  """
  def replicas(type, n \\ 3) when n in 1..3 do
    gen all(
          ancestor_ops <- list_of(op(type, member_of(@actors)), max_length: 8),
          branch_ops <-
            fixed_list(
              for actor <- Enum.take(@actors, n) do
                list_of(op(type, constant(actor)), max_length: 8)
              end
            )
        ) do
      ancestor = apply_ops(type, new(type), ancestor_ops)

      branch_ops
      |> Enum.map(&apply_ops(type, ancestor, &1))
      |> List.to_tuple()
    end
  end

  @doc "Generates a single state of `type` built from operations of any actor."
  def state(type) do
    gen all(ops <- list_of(op(type, member_of(@actors)), max_length: 12)) do
      apply_ops(type, new(type), ops)
    end
  end

  @doc "Generates one operation of `type` as data, using the given actor generator."
  def op(:g_counter, actor), do: tuple({constant(:increment), actor, integer(0..5)})

  def op(:pn_counter, actor),
    do: tuple({one_of([constant(:increment), constant(:decrement)]), actor, integer(0..5)})

  def op(:lww_register, actor),
    do:
      one_of([
        tuple({constant(:set), actor, member_of(@elements)}),
        tuple({constant(:new), actor, member_of(@elements)})
      ])

  def op(:aw_or_set, actor),
    do:
      one_of([
        tuple({constant(:add), actor, member_of(@elements)}),
        tuple({constant(:remove), actor, member_of(@elements)})
      ])

  def op(:aw_or_map, actor),
    do:
      one_of([
        tuple({constant(:bump), actor, member_of(@keys), integer(0..5)}),
        tuple({constant(:remove), actor, member_of(@keys)})
      ])

  @doc "The empty state of `type`."
  def new(:g_counter), do: CRDT.GCounter.new()
  def new(:pn_counter), do: CRDT.PNCounter.new()
  def new(:lww_register), do: CRDT.LWWRegister.new()
  def new(:aw_or_set), do: CRDT.AWORSet.new()
  def new(:aw_or_map), do: CRDT.AWORMap.new()

  @doc "Applies a list of operations produced by `op/2` to a state."
  def apply_ops(type, state, ops), do: Enum.reduce(ops, state, &apply_op(type, &1, &2))

  defp apply_op(:g_counter, {:increment, actor, n}, s), do: CRDT.GCounter.increment(s, actor, n)
  defp apply_op(:pn_counter, {:increment, actor, n}, s), do: CRDT.PNCounter.increment(s, actor, n)
  defp apply_op(:pn_counter, {:decrement, actor, n}, s), do: CRDT.PNCounter.decrement(s, actor, n)
  defp apply_op(:lww_register, {:set, _actor, v}, s), do: CRDT.LWWRegister.set(s, v)
  defp apply_op(:lww_register, {:new, _actor, v}, _s), do: CRDT.LWWRegister.new(v)
  defp apply_op(:aw_or_set, {:add, actor, v}, s), do: CRDT.AWORSet.add(s, actor, v)
  defp apply_op(:aw_or_set, {:remove, _actor, v}, s), do: CRDT.AWORSet.remove(s, v)

  defp apply_op(:aw_or_map, {:bump, actor, key, n}, s) do
    CRDT.AWORMap.update(
      s,
      actor,
      key,
      CRDT.GCounter.new(),
      &CRDT.GCounter.increment(&1, actor, n)
    )
  end

  defp apply_op(:aw_or_map, {:remove, _actor, key}, s), do: CRDT.AWORMap.remove(s, key)

  @doc """
  Generates a `CRDT.DotContext` built from `next_dot/2` and arbitrary `add/2`
  calls, so that its dot cloud may contain gaps. The result is not compressed.
  """
  def dot_context do
    gen all(ops <- list_of(dot_context_op(), max_length: 15)) do
      Enum.reduce(ops, CRDT.DotContext.new(), fn
        {:next, actor}, ctx -> ctx |> CRDT.DotContext.next_dot(actor) |> elem(1)
        {:add, actor, version}, ctx -> CRDT.DotContext.add(ctx, {actor, version})
      end)
    end
  end

  defp dot_context_op do
    one_of([
      tuple({constant(:next), member_of(@actors)}),
      tuple({constant(:add), member_of(@actors), integer(1..@max_version)})
    ])
  end

  @doc "All dots a generated `dot_context/0` can possibly contain."
  def all_dots, do: for(actor <- @actors, version <- 1..(@max_version + 15), do: {actor, version})
end
