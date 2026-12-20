defmodule CRDT.GeneratorsTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias CRDT.Generators

  @types [:g_counter, :pn_counter, :lww_register, :aw_or_set, :aw_or_map]

  for type <- @types do
    property "#{type}: state/1 produces a struct that CRDT.value/1 accepts" do
      check all(state <- Generators.state(unquote(type))) do
        _ = CRDT.value(state)
      end
    end

    property "#{type}: replicas/2 produces three states of one type" do
      check all({a, b, c} <- Generators.replicas(unquote(type), 3)) do
        assert a.__struct__ == b.__struct__
        assert b.__struct__ == c.__struct__
      end
    end
  end
end
