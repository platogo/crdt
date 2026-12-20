defmodule CRDT.LWWRegisterTest do
  use ExUnit.Case
  use ExUnitProperties

  alias CRDT.LWWRegister

  doctest CRDT.LWWRegister
  doctest CRDT.CRDT.LWWRegister

  test "new/1 takes the timestamp at runtime" do
    first = LWWRegister.new("a")
    Process.sleep(2)
    second = LWWRegister.new("b")

    assert second.timestamp > first.timestamp
    assert CRDT.value(CRDT.merge(first, second)) == "b"
    assert CRDT.value(CRDT.merge(second, first)) == "b"
  end

  test "equal timestamps are resolved the same way in both orders" do
    a = %LWWRegister{value: 1, timestamp: 5}
    b = %LWWRegister{value: 2, timestamp: 5}

    assert CRDT.merge(a, b) == CRDT.merge(b, a)
  end

  property "set/2 always wins over the state it was made from" do
    check all(
            old <- CRDT.Generators.state(:lww_register),
            value <- StreamData.member_of([1, 2, 3, 4])
          ) do
      updated = LWWRegister.set(old, value)

      assert CRDT.value(CRDT.merge(old, updated)) == value
      assert CRDT.value(CRDT.merge(updated, old)) == value
    end
  end
end
