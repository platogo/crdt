defmodule CRDT.MergeLawsTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  require CRDT.MergeLaws

  for type <- [:g_counter, :pn_counter, :lww_register, :aw_or_set] do
    CRDT.MergeLaws.merge_laws(type)
  end

  # Removing a key drops its value state, so merge order matters.
  CRDT.MergeLaws.merge_laws(:aw_or_map, [:associative])
end
