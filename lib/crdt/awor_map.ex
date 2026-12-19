defmodule CRDT.AWORMap do
  @moduledoc """
  An add-wins observed-remove map (AWORMap) is a map of keys to CRDTs based on sets.

  An AWORMap is a map of keys to CRDTs. It is a CRDT itself and can be used to
  implement other CRDTs.

  Removing a key only hides it. The value stays in the map so that merging
  never depends on the order in which replicas are merged: `entries` is
  merged for all keys, dead or alive, and `keys` decides which are visible.
  The consequence is that a removed key whose value is merged with a replica
  that still holds it shows the old value again after a re-add. A removal is
  not a reset, so use a fresh key if a value must start from scratch.
  """

  @type t :: %__MODULE__{
          keys: CRDT.AWORSet.t(),
          entries: %{CRDT.key() => CRDT.crdt()}
        }

  defstruct keys: CRDT.AWORSet.new(), entries: %{}

  @doc """
  Creates a new, empty AWORMap.

  ## Examples:

      iex> CRDT.AWORMap.new()
      %CRDT.AWORMap{
        keys: %CRDT.AWORSet{
          dot_kernel: %CRDT.DotKernel{
            dot_context: %CRDT.DotContext{version_vector: %{}, dot_cloud: []},
            entries: %{}
          }
        },
        entries: %{}
      }
  """
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc """
  Puts the given `crdt` under `key` into the AWORMap on behalf of `actor`.

  ## Examples:

      iex> CRDT.AWORMap.new() |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      %CRDT.AWORMap{
        keys: %CRDT.AWORSet{
          dot_kernel: %CRDT.DotKernel{
            dot_context: %CRDT.DotContext{version_vector: %{a: 1}, dot_cloud: []},
            entries: %{{:a, 1} => :key}
          }
        },
        entries: %{key: %CRDT.GCounter{}}
      }
  """
  @spec put(t(), CRDT.actor(), CRDT.key(), CRDT.crdt()) :: t()
  def put(%__MODULE__{keys: keys, entries: entries}, actor, key, crdt) do
    CRDT.impl_for!(crdt)

    %__MODULE__{
      keys: CRDT.AWORSet.add(keys, actor, key),
      entries: Map.put(entries, key, crdt)
    }
  end

  @doc """
  Removes `key` from the AWORMap.

  The value is kept as hidden state, see the module documentation.

  ## Examples:

      iex> CRDT.AWORMap.new() |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> |> CRDT.AWORMap.remove(:key)
      %CRDT.AWORMap{
        keys: %CRDT.AWORSet{
          dot_kernel: %CRDT.DotKernel{
            dot_context: %CRDT.DotContext{version_vector: %{a: 1}, dot_cloud: []},
            entries: %{}
          }
        },
        entries: %{key: %CRDT.GCounter{}}
      }
  """
  @spec remove(t(), CRDT.key()) :: t()
  def remove(%__MODULE__{keys: keys} = awor_map, key) do
    %__MODULE__{awor_map | keys: CRDT.AWORSet.remove(keys, key)}
  end

  @doc """
  Fetches the crdt for the given `key` from the AWORMap.

  ## Examples:

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> |> CRDT.AWORMap.fetch(:key)
      {:ok, %CRDT.GCounter{}}
  """
  @spec fetch(t(), CRDT.key()) :: {:ok, CRDT.crdt()} | :error
  def fetch(%__MODULE__{entries: entries} = awor_map, key) do
    if has_key?(awor_map, key), do: Map.fetch(entries, key), else: :error
  end

  @doc """
  Fetches the crdt for the given `key` from the AWORMap.

  If AWORMap contains `key`, the corresponding crdt is returned. If
  AWORMap doesn't contain `key`, a `KeyError` exception is raised.

  ## Examples:

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> |> CRDT.AWORMap.fetch!(:key)
      %CRDT.GCounter{}
  """
  @spec fetch!(t(), CRDT.key()) :: CRDT.crdt()
  def fetch!(%__MODULE__{} = awor_map, key) do
    case fetch(awor_map, key) do
      {:ok, crdt} -> crdt
      :error -> raise KeyError, key: key, term: awor_map
    end
  end

  @doc """
  Gets the `key` in the AWORMap. If `key` is not present in AWORMap, `default` is returned.

  ## Examples:
      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> |> CRDT.AWORMap.get(:key)
      %CRDT.GCounter{}

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.get(:key, CRDT.GCounter.new())
      %CRDT.GCounter{}
  """
  @spec get(t(), CRDT.key(), CRDT.crdt()) :: CRDT.crdt()
  def get(%__MODULE__{} = awor_map, key, default \\ nil) do
    case fetch(awor_map, key) do
      {:ok, crdt} -> crdt
      :error -> default
    end
  end

  @doc """
  Updates the `key` in the AWORMap with the given function to the crdt on behalf of `actor`.

  If `key` is present in AWORMap then the existing crdt is passed to `fun` and its result is
  used as the updated crdt of `key`. If `key` is
  not present in AWORMap, `default` is inserted as the crdt of `key`. The default
  crdt will not be passed through the update function.

  ## Examples:
      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> |> CRDT.AWORMap.update(:a, :key, CRDT.GCounter.new(a: 5), &(CRDT.GCounter.increment(&1, :a)))
      ...> |> CRDT.value()
      %{key: 1}

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.update(:a, :key, CRDT.GCounter.new(a: 5), &(CRDT.GCounter.increment(&1, :a)))
      ...> |> CRDT.value()
      %{key: 5}
  """
  @spec update(t(), CRDT.actor(), CRDT.key(), CRDT.crdt(), (CRDT.crdt() -> CRDT.crdt())) :: t()
  def update(%__MODULE__{} = awor_map, actor, key, default, fun)
      when is_function(fun) do
    CRDT.impl_for!(default)

    case fetch(awor_map, key) do
      {:ok, crdt} ->
        new_crdt = fun.(crdt)
        CRDT.impl_for!(new_crdt)
        put(awor_map, actor, key, new_crdt)

      :error ->
        put(awor_map, actor, key, default)
    end
  end

  @doc """
  Updates the `key` in the AWORMap with the given function on behalf of `actor`.

  If `key` is present in AWORMap then the existing crdt is passed to `fun` and its result is
  used as the updated value of `key`. If `key` is
  not present in AWORMap, a `KeyError` exception is raised.

  ## Examples

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> |> CRDT.AWORMap.update!(:a, :key, &(CRDT.GCounter.increment(&1, :a)))
      ...> |> CRDT.value()
      %{key: 1}
  """
  @spec update!(t(), CRDT.actor(), CRDT.key(), (CRDT.crdt() -> CRDT.crdt())) :: t()
  def update!(%__MODULE__{} = awor_map, actor, key, fun)
      when is_function(fun) do
    put(awor_map, actor, key, fun.(fetch!(awor_map, key)))
  end

  @doc """
  Check if the `key` in the AWORMap is present.
  Return true if the key is present, false otherwise.

  ## Examples

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> |> CRDT.AWORMap.has_key?(:key)
      true

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> |> CRDT.AWORMap.has_key?(:not_there)
      false
  """
  @spec has_key?(t(), CRDT.key()) :: boolean
  def has_key?(%__MODULE__{keys: keys}, key), do: key in CRDT.value(keys)
end

defimpl CRDT.Access, for: CRDT.AWORMap do
  @doc """
  Retrieves the value by recursively following the list of keys in a nested AWORMap.

  ## Examples:

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:actor, :key_a,
      ...>   CRDT.AWORMap.new() |> CRDT.AWORMap.put(
      ...>     :actor, :key_b, CRDT.GCounter.new(a: 1)))
      ...> |> CRDT.Access.get_in([:key_a, :key_b])
      %CRDT.GCounter{value: %{a: 1}}

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:actor, :key_a, CRDT.GCounter.new(a: 1))
      ...> |> CRDT.Access.get_in([:missing, :key_b])
      nil
  """
  @spec get_in(CRDT.AWORMap.t(), nonempty_list(term), CRDT.crdt() | nil) :: CRDT.crdt() | nil
  def get_in(map, list, default \\ nil)

  def get_in(map, [head], default),
    do: CRDT.AWORMap.get(map, head, default)

  def get_in(map, [head | tail], default) do
    case CRDT.AWORMap.fetch(map, head) do
      {:ok, value} -> CRDT.Access.get_in(value, tail)
      :error -> default
    end
  end

  @doc """
  Updates the value by recursively following the list of keys in a nested AWORMap
  with the given crdt on behalf of `actor`.

  ## Examples:

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:actor, :key_a,
      ...>   CRDT.AWORMap.new() |> CRDT.AWORMap.put(
      ...>     :actor, :key_b, CRDT.GCounter.new(a: 1)))
      ...> |> CRDT.Access.put_in(:actor, [:key_a, :key_b],
      ...>     CRDT.GCounter.new(a: 1, b: 2))
      ...> |> CRDT.value()
      %{key_a: %{key_b: 3}}
  """
  @spec put_in(CRDT.AWORMap.t(), CRDT.actor(), list, CRDT.crdt()) :: CRDT.crdt()
  def put_in(map, actor, [head], crdt),
    do: CRDT.AWORMap.put(map, actor, head, crdt)

  def put_in(%module{entries: _entries} = map, actor, [head | tail], crdt),
    do:
      CRDT.AWORMap.put(
        map,
        actor,
        head,
        CRDT.Access.put_in(module.fetch!(map, head), actor, tail, crdt)
      )

  @doc """
  Updates the key by recursively following the list of keys in the nested AWORMap
  with the the given function to the crdt on behalf of `actor`.

  ## Examples:

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:actor, :key_a,
      ...>   CRDT.AWORMap.new() |> CRDT.AWORMap.put(
      ...>     :actor, :key_b, CRDT.GCounter.new(a: 1)))
      ...> |> CRDT.Access.update_in(:actor, [:key_a, :key_b],
      ...>     &(CRDT.GCounter.increment(&1, :a)))
      ...> |> CRDT.value()
      %{key_a: %{key_b: 2}}

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:actor, :key_a,
      ...>     CRDT.AWORMap.new()
      ...>     |> CRDT.AWORMap.put(:actor, :key_b,
      ...>       CRDT.GCounter.new(a: 1)))
      ...> |> CRDT.Access.update_in(:actor, [:key_a, :key_b], :fail)
      ...> |> CRDT.value()
      ** (FunctionClauseError) no function clause matching in CRDT.Access.CRDT.AWORMap.update_in/4

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:actor, :key_a,
      ...>   CRDT.AWORMap.new()
      ...>   |> CRDT.AWORMap.put(:actor, :key_b, CRDT.GCounter.new(a: 1)))
      ...> |> CRDT.Access.update_in(:actor, :key_a,
      ...>   &(CRDT.AWORMap.put(&1, :actor, :key_b, CRDT.GCounter.new(a: 1, b: 2))))
      ...> |> CRDT.value()
      ** (FunctionClauseError) no function clause matching in CRDT.Access.CRDT.AWORMap.update_in/4

  """
  @spec update_in(CRDT.AWORMap.t(), CRDT.actor(), list, (CRDT.crdt() -> CRDT.crdt())) ::
          CRDT.AWORMap.t()
  def update_in(map, actor, [head], fun) when is_function(fun, 1),
    do: CRDT.AWORMap.update!(map, actor, head, fun)

  def update_in(map, actor, [head | tail], fun)
      when is_function(fun, 1),
      do: CRDT.AWORMap.update!(map, actor, head, &CRDT.Access.update_in(&1, actor, tail, fun))
end

defimpl CRDT, for: CRDT.AWORMap do
  @doc """
  Returns the map value.

  ## Examples:

      iex> CRDT.AWORMap.new()
      ...> |> CRDT.AWORMap.put(:a, :counter, CRDT.GCounter.new(a: 1, b: 2))
      ...> |> CRDT.AWORMap.put(
      ...>   :a,
      ...>   :map,
      ...>   CRDT.AWORMap.new() |> CRDT.AWORMap.put(:a, :key, CRDT.GCounter.new())
      ...> )
      ...> |> CRDT.value()
      %{counter: 3, map: %{key: 0}}
  """
  def value(%CRDT.AWORMap{keys: keys, entries: entries}) do
    for key <- CRDT.value(keys), into: %{} do
      {key, CRDT.value(Map.fetch!(entries, key))}
    end
  end

  @doc """
  Merges two AWORMaps.

  ## Examples:

      iex> CRDT.merge(
      ...>   CRDT.AWORMap.new()
      ...>   |> CRDT.AWORMap.put(:a, :counter, CRDT.GCounter.new(a: 1)),
      ...>   CRDT.AWORMap.new()
      ...>   |> CRDT.AWORMap.put(:b, :counter, CRDT.GCounter.new(b: 2))
      ...> )
      %CRDT.AWORMap{
        keys: %CRDT.AWORSet{
          dot_kernel: %CRDT.DotKernel{
            dot_context: %CRDT.DotContext{
              version_vector: %{a: 1, b: 1},
              dot_cloud: []
            },
            entries: %{{:a, 1} => :counter, {:b, 1} => :counter}
          }
        },
        entries: %{counter: %CRDT.GCounter{value: %{a: 1, b: 2}}}
      }
  """
  def merge(
        %CRDT.AWORMap{keys: keys_a, entries: entries_a},
        %CRDT.AWORMap{keys: keys_b, entries: entries_b}
      ) do
    keys = CRDT.merge(keys_a, keys_b)

    # Values of removed keys are merged as well, otherwise the result would
    # depend on the order of merges.
    entries =
      Map.merge(entries_a, entries_b, fn _key, crdt_a, crdt_b -> CRDT.merge(crdt_a, crdt_b) end)

    %CRDT.AWORMap{keys: keys, entries: entries}
  end
end
