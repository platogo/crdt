defmodule CRDT.DotKernel do
  @moduledoc """
  A DotKernel is a data structure that contains a DotContext and a map of dots to values.

  The DotContext is a version vector that records which dots have been seen. A removed
  value is deleted from the entries but its dot stays in the context, which tells
  `merge/2` that the dot was removed and must not come back.
  """

  @type actor :: CRDT.DotContext.actor()
  @type dot :: CRDT.DotContext.dot()
  @type value :: term

  @type t :: %__MODULE__{
          dot_context: CRDT.DotContext.t(),
          entries: %{dot => value}
        }

  defstruct dot_context: CRDT.DotContext.new(), entries: %{}

  @doc """
  Creates a new, empty DotKernel.

  ## Examples

      iex> CRDT.DotKernel.new()
      %CRDT.DotKernel{
        dot_context: %CRDT.DotContext{version_vector: %{}},
        entries: %{}
      }
  """
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  Adds a `value` to the DotKernel on behalf of `actor`.
  Returns the updated DotKernel.

  ## Examples

      iex> CRDT.DotKernel.new() |> CRDT.DotKernel.add(:a, "value")
      %CRDT.DotKernel{
        dot_context: %CRDT.DotContext{version_vector: %{a: 1}},
        entries: %{{:a, 1} => "value"}
      }

  """
  @spec add(t(), actor(), value()) :: t()
  def add(%__MODULE__{dot_context: dot_context, entries: entries}, actor, value) do
    {dot, dot_context} = CRDT.DotContext.next_dot(dot_context, actor)

    %__MODULE__{
      dot_context: dot_context,
      entries: Map.put(entries, dot, value)
    }
  end

  @doc """
  Removes a `value` from the DotKernel.

  ## Examples

      iex> CRDT.DotKernel.new()
      ...> |> CRDT.DotKernel.add(:a, "value")
      ...> |> CRDT.DotKernel.remove("value")
      %CRDT.DotKernel{
        dot_context: %CRDT.DotContext{version_vector: %{a: 1}},
        entries: %{}
      }

  """
  @spec remove(t(), value()) :: t()
  def remove(%__MODULE__{entries: entries} = dot_kernel, value) do
    entries =
      for {dot, entry_value} <- entries, entry_value == value, reduce: entries do
        entries ->
          # The corresponding dot says in the dot context and acts as a tombstone.
          # So we can avoid reading it when merging with an out of date replica.
          Map.delete(entries, dot)
      end

    %__MODULE__{dot_kernel | entries: entries}
  end

  @doc """
  Returns active values.

  ## Examples

      iex> CRDT.DotKernel.new()
      ...> |> CRDT.DotKernel.add(:a, "value")
      ...> |> CRDT.DotKernel.values()
      ["value"]

  """
  @spec values(t()) :: list()
  def values(%__MODULE__{entries: entries}) do
    Map.values(entries)
  end

  @doc """
  Merges two DotKernels.

  ## Examples

      iex> CRDT.DotKernel.new()
      ...> |> CRDT.DotKernel.add(:a, "value1")
      ...> |> CRDT.DotKernel.add(:a, "value2")
      ...> |> CRDT.DotKernel.merge(
      ...>   CRDT.DotKernel.new()
      ...>   |> CRDT.DotKernel.add(:a, "value1")
      ...>   |> CRDT.DotKernel.add(:a, "value2")
      ...>   |> CRDT.DotKernel.remove("value2")
      ...> )
      %CRDT.DotKernel{
        dot_context: %CRDT.DotContext{version_vector: %{a: 2}},
        entries: %{{:a, 1} => "value1"}
      }
  """
  @spec merge(t(), t()) :: t()
  def merge(
        %__MODULE__{dot_context: dot_context_a, entries: entries_a},
        %__MODULE__{dot_context: dot_context_b, entries: entries_b}
      ) do
    entries =
      for {dot, value} <- entries_b, reduce: entries_a do
        entries ->
          if CRDT.DotContext.contains?(dot_context_a, dot) do
            # A has already seen this dot — either it's still in entries_a or A removed it.
            entries
          else
            # A hasn't seen this dot — add it from B.
            Map.put(entries, dot, value)
          end
      end

    entries =
      for {dot, _value} <- entries_a, reduce: entries do
        entries ->
          if CRDT.DotContext.contains?(dot_context_b, dot) and not Map.has_key?(entries_b, dot) do
            # Remove entries that were deleted in b.
            Map.delete(entries, dot)
          else
            entries
          end
      end

    %__MODULE__{
      dot_context: CRDT.DotContext.merge(dot_context_a, dot_context_b),
      entries: entries
    }
  end
end
