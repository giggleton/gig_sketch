defmodule GigSketch.CornersTest do
  use ExUnit.Case, async: true

  alias GigSketch.Corners

  @box [{0.0, 0.0}, {10.0, 0.0}, {10.0, 4.0}, {0.0, 4.0}]

  defp near?({x, y}, {other_x, other_y}),
    do: abs(x - other_x) < 1.0e-9 and abs(y - other_y) < 1.0e-9

  test "gives the corners alone at a share of 0" do
    assert Corners.rounded(@box, 0) == @box
  end

  # A quarter of an ellipse about {2, 0.8}, 2 across and 0.8 up: 0.4 of half of each side.
  test "rounds each corner from the side before it to the side after it, in six places" do
    rounded = Corners.rounded(@box, 0.4)
    assert Enum.count(rounded) == 24

    assert near?(Enum.at(rounded, 0), {0.0, 0.8})
    assert near?(Enum.at(rounded, 5), {2.0, 0.0})
    assert near?(Enum.at(rounded, 6), {8.0, 0.0})
    assert near?(Enum.at(rounded, 11), {10.0, 0.8})
    assert near?(Enum.at(rounded, 23), {0.0, 3.2})

    for {x, y} <- Enum.take(rounded, 6) do
      assert_in_delta ((x - 2) / 2) ** 2 + ((y - 0.8) / 0.8) ** 2, 1.0, 1.0e-9
    end
  end

  test "makes an ellipse at a share of 1, giving the place two corners share once" do
    rounded = Corners.rounded(@box, 1)
    assert Enum.count(rounded) == 20

    for {x, y} <- rounded do
      assert_in_delta ((x - 5) / 5) ** 2 + ((y - 2) / 2) ** 2, 1.0, 1.0e-9
    end
  end

  # The box turned a quarter of a turn, and leaned over by half its height.
  test "rounds a box along its own sides, whichever way they lie" do
    for turn <- [fn {x, y} -> {-y, x} end, fn {x, y} -> {x + y / 2, y} end] do
      expected = @box |> Corners.rounded(0.4) |> Enum.map(turn)
      rounded = @box |> Enum.map(turn) |> Corners.rounded(0.4)
      assert Enum.all?(Enum.zip_with(rounded, expected, &near?/2))
    end
  end

  test "drops each place given twice running, and a last one that is the first" do
    ring = [{0.0, 0.0}, {0.0, 0.0}, {1.0, 0.0}, {1.0, 1.0}, {1.0, 1.0}, {0.0, 0.0}]
    assert Corners.distinct(ring) == [{0.0, 0.0}, {1.0, 0.0}, {1.0, 1.0}]
    assert Corners.distinct([{1.0, 1.0}, {1.0, 1.0}]) == [{1.0, 1.0}]
  end
end
