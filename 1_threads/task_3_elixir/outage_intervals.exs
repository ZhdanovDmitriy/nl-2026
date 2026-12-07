defmodule OutageIntervals do
  def parse_file(path) do
    {intervals, bad} =
      path
      |> File.stream!()
      |> Enum.reduce({%{}, 0}, fn raw, {acc, bad} ->
        case parse_line(String.trim(raw)) do
          {:ok, line_id, start_s, end_s} ->
            {Map.update(acc, line_id, [{start_s, end_s}], &[{start_s, end_s} | &1]), bad}

          :skip ->
            {acc, bad}

          :error ->
            {acc, bad + 1}
        end
      end)

    {:ok, intervals, bad}
  rescue
    error ->
      {:error, Exception.message(error)}
  end

  defp parse_line(""), do: :skip
  defp parse_line("#" <> _), do: :skip

  defp parse_line(line) do
    case String.split(line) do
      [line_id, start_s, end_s] ->
        with {id, ""} <- Integer.parse(line_id),
             {start_v, ""} <- Integer.parse(start_s),
             {end_v, ""} <- Integer.parse(end_s),
             true <- end_v > start_v do
          {:ok, id, start_v, end_v}
        else
          _ -> :error
        end

      _ ->
        :error
    end
  end

  def merge_intervals(intervals) do
    intervals
    |> Enum.sort()
    |> Enum.reduce([], fn {start_s, end_s}, acc ->
      case acc do
        [{prev_start, prev_end} | rest] when start_s <= prev_end ->
          [{prev_start, max(prev_end, end_s)} | rest]

        _ ->
          [{start_s, end_s} | acc]
      end
    end)
    |> Enum.reverse()
  end

  def total_length(intervals) do
    Enum.reduce(intervals, 0, fn {start_s, end_s}, acc -> acc + end_s - start_s end)
  end

  defp finish_or_loop(state) do
    if state.files >= state.total do
      send(state.parent, {:result, state})
    else
      collect(state)
    end
  end

  def collect(state) do
    receive do
      {:file, name, intervals, bad} ->
        merged =
          Map.merge(state.by_line, intervals, fn _line, left, right -> left ++ right end)

        finish_or_loop(%{
          state
          | by_line: merged,
            files: state.files + 1,
            bad: state.bad + bad,
            names: [name | state.names]
        })

      {:file_error, name, reason} ->
        finish_or_loop(%{
          state
          | files: state.files + 1,
            names: ["#{name}: #{reason}" | state.names]
        })
    end
  end

  def start(files) do
    parent = self()
    total = length(files)

    collector =
      spawn(fn ->
        collect(%{by_line: %{}, files: 0, bad: 0, total: total, parent: parent, names: []})
      end)

    Enum.each(files, fn path ->
      spawn_link(fn ->
        case parse_file(path) do
          {:ok, intervals, bad} -> send(collector, {:file, path, intervals, bad})
          {:error, reason} -> send(collector, {:file_error, path, reason})
        end
      end)
    end)

    receive do
      {:result, state} -> state
    after
      30_000 -> raise "коллектор не ответил за 30 секунд"
    end
  end

  def run(files) do
    if files == [] do
      IO.puts("usage: elixir outage_intervals.exs <log files>")
      System.halt(2)
    end

    state = start(files)

    lines =
      state.by_line
      |> Enum.map(fn {line_id, intervals} ->
        merged = merge_intervals(intervals)
        {line_id, merged, total_length(merged)}
      end)
      |> Enum.sort_by(fn {line_id, _, _} -> line_id end)

    grand_total = Enum.reduce(lines, 0, fn {_, _, len}, acc -> acc + len end)

    IO.puts("files: #{state.files}, bad lines: #{state.bad}")
    IO.puts("")
    IO.puts("line_id  intervals                                   downtime")

    Enum.each(lines, fn {line_id, merged, len} ->
      text =
        merged
        |> Enum.map(fn {a, b} -> "[#{a},#{b})" end)
        |> Enum.join(" ")

      IO.puts(
        String.pad_trailing(Integer.to_string(line_id), 8) <>
          String.pad_trailing(text, 44) <> Integer.to_string(len)
      )
    end)

    IO.puts("")
    IO.puts("total downtime: #{grand_total}")
  end
end

files =
  System.argv()
  |> Enum.flat_map(fn arg ->
    pattern = String.replace(arg, "\\", "/")
    Path.wildcard(pattern)
  end)
  |> Enum.uniq()

OutageIntervals.run(files)
