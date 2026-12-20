defmodule CRDT.MergeLaws do
  @moduledoc """
  Property tests for the laws every `CRDT.merge/2` must satisfy.

  `merge_laws(type, known_failures)` defines commutativity, associativity and idempotence
  properties in the calling test module. States are compared with `observe/1`,
  which normalizes `CRDT.value/1` so that unordered results compare equal.
  Laws listed in `known_failures` (`:commutative`, `:associative`,
  `:idempotent`) are tagged `:known_failure`, which `test_helper.exs` excludes.
  """

  defmacro merge_laws(type, known_failures \\ []) do
    quote bind_quoted: [type: type, known_failures: known_failures] do
      if :commutative in known_failures, do: @tag(:known_failure)

      property "#{type}: merge is commutative" do
        check all({a, b, _c} <- CRDT.Generators.replicas(unquote(type)), max_runs: 200) do
          assert CRDT.MergeLaws.observe(CRDT.merge(a, b)) ==
                   CRDT.MergeLaws.observe(CRDT.merge(b, a))
        end
      end

      if :associative in known_failures, do: @tag(:known_failure)

      property "#{type}: merge is associative" do
        check all({a, b, c} <- CRDT.Generators.replicas(unquote(type)), max_runs: 200) do
          assert CRDT.MergeLaws.observe(CRDT.merge(CRDT.merge(a, b), c)) ==
                   CRDT.MergeLaws.observe(CRDT.merge(a, CRDT.merge(b, c)))
        end
      end

      if :idempotent in known_failures, do: @tag(:known_failure)

      property "#{type}: merge is idempotent" do
        check all(a <- CRDT.Generators.state(unquote(type)), max_runs: 200) do
          assert CRDT.MergeLaws.observe(CRDT.merge(a, a)) == CRDT.MergeLaws.observe(a)
        end
      end
    end
  end

  @doc "The observable value of a CRDT, with unordered collections sorted."
  def observe(crdt), do: crdt |> CRDT.value() |> normalize()

  defp normalize(%MapSet{} = set), do: set |> MapSet.to_list() |> Enum.sort()
  defp normalize(list) when is_list(list), do: list |> Enum.map(&normalize/1) |> Enum.sort()

  defp normalize(%{} = map) when not is_struct(map),
    do: map |> Enum.map(fn {k, v} -> {k, normalize(v)} end) |> Enum.sort()

  defp normalize(other), do: other
end
