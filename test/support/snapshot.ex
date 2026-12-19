defmodule GigSketchTest.Snapshot do
  @moduledoc false

  # Seeded snapshots: what a drawing function returns for fixed inputs from a fixed seed, kept as
  # an Elixir term in `test/snapshots/<name>.term` and compared exactly once every float is rounded
  # to a millionth of a point, finer than any drawing shows and coarser than the last bit a
  # platform's `:math` may differ in. The tests beside each snapshot match the numbers to
  # ggsketch's by band; a snapshot pins them, so any change to a calibration or its arithmetic
  # shows. A change made on purpose rewrites them, `GIG_SKETCH_WRITE_SNAPSHOTS=1 mix test`, and
  # its diff is reviewed as a change to the drawing.

  import ExUnit.Assertions

  @directory Path.expand("../snapshots", __DIR__)

  @spec assert_snapshot(String.t(), term()) :: :ok
  def assert_snapshot(name, value) do
    path = Path.join(@directory, name <> ".term")
    rounded = rounded(value)

    if System.get_env("GIG_SKETCH_WRITE_SNAPSHOTS") == "1" do
      File.mkdir_p!(@directory)
      File.write!(path, inspect(rounded, limit: :infinity, pretty: true) <> "\n")
    else
      assert File.exists?(path),
             "no snapshot #{name}: write it with GIG_SKETCH_WRITE_SNAPSHOTS=1 mix test"

      {expected, _bindings} = Code.eval_file(path)

      if rounded != expected,
        do: flunk("#{name} differs from its snapshot, #{Path.relative_to_cwd(path)}")
    end

    :ok
  end

  defp rounded(value) when is_float(value), do: Float.round(value, 6) + 0.0

  defp rounded(value) when is_tuple(value),
    do: value |> Tuple.to_list() |> rounded() |> List.to_tuple()

  defp rounded(value) when is_list(value), do: Enum.map(value, &rounded/1)
  defp rounded(value), do: value
end
