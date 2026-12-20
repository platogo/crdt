defmodule CRDT.PropertiesTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias CRDT.{AWORMap, AWORSet, DotContext, GCounter, Generators, PNCounter}

  @elements [1, 2, 3, 4]
  @keys [:k1, :k2, :k3]

  defp total(counts), do: counts |> Map.values() |> Enum.sum()

  describe "counters" do
    property "GCounter merge never decreases the value or any actor's count" do
      check all({a, b, _c} <- Generators.replicas(:g_counter)) do
        merged = CRDT.merge(a, b)

        assert CRDT.value(merged) >= max(CRDT.value(a), CRDT.value(b))

        for {actor, count} <- Map.merge(a.value, b.value, fn _, x, y -> max(x, y) end) do
          assert merged.value[actor] >= count
        end
      end
    end

    property "PNCounter merge never decreases the increments or decrements" do
      check all({a, b, _c} <- Generators.replicas(:pn_counter)) do
        merged = CRDT.merge(a, b)

        assert total(merged.pos) >= max(total(a.pos), total(b.pos))
        assert total(merged.neg) >= max(total(a.neg), total(b.neg))
      end
    end

    property "merging with an older state of the same replica changes nothing" do
      check all(
              ops <-
                list_of(Generators.op(:pn_counter, member_of(Generators.actors())),
                  max_length: 10
                ),
              split <- integer(0..10)
            ) do
        older = Generators.apply_ops(:pn_counter, PNCounter.new(), Enum.take(ops, split))
        newer = Generators.apply_ops(:pn_counter, PNCounter.new(), ops)

        assert CRDT.merge(older, newer) == newer
        assert CRDT.merge(newer, older) == newer
      end
    end
  end

  describe "AWORSet" do
    property "a concurrent add wins over a remove" do
      check all(
              ancestor <- Generators.state(:aw_or_set),
              element <- member_of(@elements)
            ) do
        adder = AWORSet.add(ancestor, :a, element)
        remover = AWORSet.remove(ancestor, element)

        assert element in CRDT.value(CRDT.merge(adder, remover))
        assert element in CRDT.value(CRDT.merge(remover, adder))
      end
    end

    property "a remove of an observed add removes the element" do
      check all(
              state <- Generators.state(:aw_or_set),
              element <- member_of(@elements)
            ) do
        removed = AWORSet.remove(state, element)

        refute element in CRDT.value(CRDT.merge(state, removed))
        refute element in CRDT.value(CRDT.merge(removed, state))
      end
    end

    property "an element added after a remove is present after merging" do
      check all(
              state <- Generators.state(:aw_or_set),
              element <- member_of(@elements)
            ) do
        re_added = state |> AWORSet.remove(element) |> AWORSet.add(:a, element)

        assert element in CRDT.value(CRDT.merge(state, re_added))
        assert element in CRDT.value(CRDT.merge(re_added, state))
      end
    end
  end

  describe "AWORMap" do
    property "a concurrent put wins over a remove" do
      check all(ancestor <- Generators.state(:aw_or_map), key <- member_of(@keys)) do
        putter = AWORMap.put(ancestor, :a, key, GCounter.new(a: 1))
        remover = AWORMap.remove(ancestor, key)

        for merged <- [CRDT.merge(putter, remover), CRDT.merge(remover, putter)] do
          assert AWORMap.has_key?(merged, key)
          assert AWORMap.fetch!(merged, key).value[:a] >= 1
        end
      end
    end

    property "a remove of an observed key hides it" do
      check all(state <- Generators.state(:aw_or_map), key <- member_of(@keys)) do
        removed = AWORMap.remove(state, key)

        refute AWORMap.has_key?(CRDT.merge(state, removed), key)
        refute AWORMap.has_key?(CRDT.merge(removed, state), key)
        refute Map.has_key?(CRDT.value(CRDT.merge(removed, state)), key)
      end
    end

    property "values of a key that stays present are merged" do
      check all(
              ancestor <- Generators.state(:aw_or_map),
              key <- member_of(@keys),
              x <- integer(1..5),
              y <- integer(1..5)
            ) do
        a = AWORMap.put(ancestor, :a, key, GCounter.new(a: x))
        b = AWORMap.put(ancestor, :b, key, GCounter.new(b: y))

        assert CRDT.value(CRDT.merge(a, b))[key] == x + y
      end
    end
  end

  describe "DotContext" do
    property "next_dot returns a dot that was not contained before" do
      check all(context <- Generators.dot_context(), actor <- member_of(Generators.actors())) do
        {dot, next} = DotContext.next_dot(context, actor)

        refute DotContext.contains?(context, dot)
        assert DotContext.contains?(next, dot)
      end
    end

    property "next_dot keeps all dots of the context" do
      check all(context <- Generators.dot_context(), actor <- member_of(Generators.actors())) do
        {_dot, next} = DotContext.next_dot(context, actor)

        for dot <- Generators.all_dots(), DotContext.contains?(context, dot) do
          assert DotContext.contains?(next, dot)
        end
      end
    end

    property "merge contains exactly the dots of both contexts" do
      check all(a <- Generators.dot_context(), b <- Generators.dot_context()) do
        merged = DotContext.merge(a, b)

        for dot <- Generators.all_dots() do
          assert DotContext.contains?(merged, dot) ==
                   (DotContext.contains?(a, dot) or DotContext.contains?(b, dot))
        end
      end
    end

    property "merge is commutative, associative and idempotent" do
      check all(
              a <- Generators.dot_context(),
              b <- Generators.dot_context(),
              c <- Generators.dot_context()
            ) do
        assert DotContext.merge(a, b) == DotContext.merge(b, a)

        assert DotContext.merge(DotContext.merge(a, b), c) ==
                 DotContext.merge(a, DotContext.merge(b, c))

        assert DotContext.merge(a, a) == a
      end
    end

    test "states keep the empty dot_cloud field that older releases pattern match on" do
      context = DotContext.new()
      {_dot, next} = DotContext.next_dot(context, :a)

      for built <- [context, next, DotContext.merge(next, context)] do
        assert %DotContext{dot_cloud: []} = built
      end

      set = CRDT.AWORSet.new() |> CRDT.AWORSet.add(:a, 1) |> CRDT.merge(CRDT.AWORSet.new())
      assert %DotContext{dot_cloud: []} = set.dot_kernel.dot_context
    end

    test "contexts without the dot_cloud field are accepted" do
      bare = Map.delete(DotContext.new(), :dot_cloud)
      {_dot, next} = DotContext.next_dot(DotContext.new(), :b)

      # apply/3 keeps the compiler from rejecting the deliberately malformed struct
      assert DotContext.contains?(apply(DotContext, :merge, [bare, next]), {:b, 1})
      assert DotContext.contains?(apply(DotContext, :merge, [next, bare]), {:b, 1})
      assert {{:a, 1}, _} = apply(DotContext, :next_dot, [bare, :a])
    end
  end
end
