defmodule CRDT.MergeLawsTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  require CRDT.MergeLaws

  for type <- [:g_counter, :pn_counter, :lww_register, :aw_or_set, :aw_or_map] do
    CRDT.MergeLaws.merge_laws(type)
  end
end
