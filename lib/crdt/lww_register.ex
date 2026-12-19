defmodule CRDT.LWWRegister do
  @moduledoc """
  A last-write-wins register

  Is used to store simple values with a timestamp. Using `merge` on two registers
  will result in creating a register with the value corresponding to the most
  recent timestamp.

  If two registers have the same timestamp, the one with the greater value
  according to Erlang term ordering wins. This keeps `merge` independent of the
  order of its arguments.
  """

  @type t :: %CRDT.LWWRegister{
          value: term() | nil,
          timestamp: pos_integer()
        }

  defstruct value: nil, timestamp: 0

  @doc """
  Creates a new register with the value set to the supplied parameter or nil
  and the current timestamp as returned by `System.system_time/0`

      iex> CRDT.LWWRegister.new() |> CRDT.value()
      nil

      iex> CRDT.LWWRegister.new("data") |> CRDT.value()
      "data"

      iex> register = CRDT.LWWRegister.new("data")
      ...> register.timestamp > 0
      true

  """
  @spec new :: t()
  def new, do: new(nil)

  @spec new(term()) :: t()
  def new(data), do: %CRDT.LWWRegister{value: data, timestamp: System.system_time()}

  @doc """
  Sets the value of the register to the supplied parameter and updates the
  timestamp to the current timestamp as returned by `System.system_time/0`.

  The new timestamp is always greater than the register's own, even if the
  clock has not advanced or went backwards, so a set always wins over the
  state it was made from.

      iex> CRDT.LWWRegister.new() |> CRDT.LWWRegister.set("data")
      ...> |> CRDT.value()
      "data"

  """
  @spec set(t(), term()) :: t()
  def set(%CRDT.LWWRegister{timestamp: timestamp}, data) do
    %CRDT.LWWRegister{value: data, timestamp: max(System.system_time(), timestamp + 1)}
  end
end

defimpl CRDT, for: CRDT.LWWRegister do
  @moduledoc """
  Implements the CRDT behaviour for the LWWRegister
  """
  @doc """
  Returns the value of the register

      iex> CRDT.LWWRegister.new("data") |> CRDT.value()
      "data"
  """
  def value(register), do: register.value

  @doc """
  Merges two registers and returns a new register with the value corresponding
  to the most recent timestamp. Equal timestamps are resolved by comparing the
  values with Erlang term ordering.

      iex> CRDT.LWWRegister.new("data") |> CRDT.merge(CRDT.LWWRegister.new("data2"))
      ...> |> CRDT.value()
      "data2"
  """

  def merge(register1, register2) do
    if {register1.timestamp, register1.value} >= {register2.timestamp, register2.value} do
      register1
    else
      register2
    end
  end
end
