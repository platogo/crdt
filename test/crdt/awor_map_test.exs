defmodule CRDT.AWORMapTest do
  use ExUnit.Case
  doctest CRDT.AWORMap
  doctest CRDT.CRDT.AWORMap
  doctest CRDT.Access.CRDT.AWORMap

  describe "put/4" do
    test "raises if value is not a CRDT" do
      assert_raise Protocol.UndefinedError, fn ->
        CRDT.AWORMap.new() |> CRDT.AWORMap.put(:a, :key, "value")
      end
    end
  end

  describe "remove/2 with concurrent re-add" do
    alias CRDT.{AWORMap, GCounter}

    # b still has the key, c removed it, a removed and re-added it.
    setup do
      ancestor =
        AWORMap.new()
        |> AWORMap.put(:a, :k, GCounter.new())
        |> AWORMap.update!(:a, :k, &GCounter.increment(&1, :a, 1))

      a = ancestor |> AWORMap.remove(:k) |> AWORMap.put(:a, :k, GCounter.new())
      %{a: a, b: ancestor, c: AWORMap.remove(ancestor, :k)}
    end

    test "merge is associative", %{a: a, b: b, c: c} do
      left = CRDT.merge(CRDT.merge(a, b), c)
      right = CRDT.merge(a, CRDT.merge(b, c))

      assert CRDT.value(left) == CRDT.value(right)
    end

    test "merge is commutative", %{a: a, b: b, c: c} do
      assert CRDT.value(CRDT.merge(a, CRDT.merge(b, c))) ==
               CRDT.value(CRDT.merge(CRDT.merge(c, b), a))
    end
  end

  describe "removed keys" do
    alias CRDT.{AWORMap, GCounter}

    setup do
      map =
        AWORMap.new()
        |> AWORMap.put(:a, :k, GCounter.new(a: 1))
        |> AWORMap.remove(:k)

      %{map: map}
    end

    test "are hidden from reads", %{map: map} do
      refute AWORMap.has_key?(map, :k)
      assert AWORMap.fetch(map, :k) == :error
      assert AWORMap.get(map, :k) == nil
      assert CRDT.value(map) == %{}
      assert CRDT.Access.get_in(map, [:k]) == nil
    end

    test "update/5 uses the default instead of the removed value", %{map: map} do
      updated = AWORMap.update(map, :a, :k, GCounter.new(), &GCounter.increment(&1, :a, 1))

      assert CRDT.value(updated) == %{k: 0}
    end

    test "update!/4 raises", %{map: map} do
      assert_raise KeyError, fn -> AWORMap.update!(map, :a, :k, & &1) end
    end

    test "keep their state when merged with a concurrent add" do
      base = AWORMap.new() |> AWORMap.put(:a, :k, GCounter.new(a: 1))
      removed = AWORMap.remove(base, :k)
      re_added = AWORMap.put(base, :b, :k, GCounter.new(b: 2))

      assert CRDT.value(CRDT.merge(removed, re_added)) == %{k: 3}
    end
  end

  describe "KeyError on missing keys" do
    test "fetch!/2 raises on missing key" do
      assert_raise KeyError, fn ->
        CRDT.AWORMap.new() |> CRDT.AWORMap.fetch!(:key)
      end
    end

    test "update!/4 raises on missing key" do
      assert_raise KeyError, fn ->
        CRDT.AWORMap.new()
        |> CRDT.AWORMap.update!(:a, :key, &CRDT.GCounter.increment(&1, :a))
      end
    end

    test "Access.get_in/2 returns nil on missing key" do
      assert CRDT.AWORMap.new() |> CRDT.Access.get_in([:key_a, :key_b]) == nil
    end

    test "Access.put_in/4 raises on missing key" do
      assert_raise KeyError, fn ->
        CRDT.AWORMap.new()
        |> CRDT.Access.put_in(:actor, [:key_a, :key_b], CRDT.GCounter.new(a: 1, b: 2))
      end
    end

    test "Access.update_in/4 raises on missing key" do
      assert_raise KeyError, fn ->
        CRDT.AWORMap.new()
        |> CRDT.Access.update_in(:actor, [:key_a, :key_b], &CRDT.GCounter.increment(&1, :a))
      end
    end

    test "Access.update_in/4 raises on missing nested key" do
      assert_raise KeyError, fn ->
        CRDT.AWORMap.new()
        |> CRDT.AWORMap.put(:actor, :key_a, CRDT.AWORMap.new())
        |> CRDT.Access.update_in(:actor, [:key_a, :key_b], &CRDT.GCounter.increment(&1, :a))
      end
    end
  end
end
