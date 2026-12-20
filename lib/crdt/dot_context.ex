defmodule CRDT.DotContext do
  @moduledoc """
  A DotContext records which events a replica has seen.

  It is a version vector: a map from actors to the highest version of a dot
  seen from that actor. A dot `{actor, version}` is contained if `version` is
  at most the version stored for `actor`. This is correct because replicas
  exchange their full state, so a replica that has seen version `n` of an actor
  has also seen all versions before it.

  The struct still has a `dot_cloud` field. It is always empty and ignored, and
  only exists so that replicas that run a release which reads it keep working
  while a new release rolls out. It will be removed afterwards.
  """

  @type actor :: term
  @type version :: pos_integer
  @type dot :: {actor, version}

  @type t :: %__MODULE__{version_vector: %{actor => version}, dot_cloud: []}

  defstruct version_vector: %{}, dot_cloud: []

  @doc """
  Creates a new, empty DotContext.

  ## Examples

        iex> CRDT.DotContext.new()
        %CRDT.DotContext{version_vector: %{}}
  """
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  Checks if `dot_context` contains `dot`.

  ## Examples

      iex> CRDT.DotContext.new() |> CRDT.DotContext.contains?({:a, 1})
      false

      iex> {_dot, context} = CRDT.DotContext.new() |> CRDT.DotContext.next_dot(:a)
      ...> CRDT.DotContext.contains?(context, {:a, 1})
      true
  """
  @spec contains?(t(), dot()) :: boolean
  def contains?(%__MODULE__{version_vector: version_vector}, {actor, version}) do
    Map.get(version_vector, actor, 0) >= version
  end

  @doc """
  Returns the next dot for `actor` and the updated DotContext.

  ## Examples

      iex> CRDT.DotContext.new() |> CRDT.DotContext.next_dot(:a)
      {{:a, 1}, %CRDT.DotContext{version_vector: %{a: 1}}}
  """
  @spec next_dot(t(), actor()) :: {dot(), t()}
  def next_dot(%__MODULE__{version_vector: version_vector} = dot_context, actor) do
    version = Map.get(version_vector, actor, 0) + 1

    {{actor, version}, %{dot_context | version_vector: Map.put(version_vector, actor, version)}}
  end

  @doc """
  Merges two DotContexts by taking the higher version per actor.

  ## Examples

      iex> a = %CRDT.DotContext{version_vector: %{a: 2, b: 1}}
      ...> b = %CRDT.DotContext{version_vector: %{a: 1, c: 4}}
      ...> CRDT.DotContext.merge(a, b)
      %CRDT.DotContext{version_vector: %{a: 2, b: 1, c: 4}}
  """
  @spec merge(t(), t()) :: t()
  def merge(
        %__MODULE__{version_vector: version_vector_a},
        %__MODULE__{version_vector: version_vector_b}
      ) do
    %__MODULE__{
      version_vector: Map.merge(version_vector_a, version_vector_b, fn _, a, b -> max(a, b) end)
    }
  end
end
