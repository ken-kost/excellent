defmodule Excellent.Slots.TextImporter do
  @moduledoc """
  Parses a free-form key-value text representation of the TV broadcast slot
  schedule into the same row maps `Excellent.Slots.WorkbookImporter` produces.

  The format is intentionally simple so a user can paste it into a textarea:

    * Each row is a block of `Column: value` pairs, one pair per line.
    * Column names accept either the English workbook headers (`SlotIndex`,
      `Date`, `Planned Start`, `Program Code`, `Program Name`, `Break #`,
      `Break Type`, `Position`, `Duration (s)`, `Rate Card`, `Base Price`,
      `Currency`, `Status`) or their Croatian equivalents (`Šifra slota`,
      `Datum`, `Planirani početak`, `Šifra programa`, `Naziv programa`,
      `Broj bloka`, `Vrsta bloka`, `Pozicija`, `Trajanje`, `Cjenik`,
      `Cijena`, `Valuta`, `Status`). Both can be mixed within the same
      block.
    * Whitespace around the `:` separator is allowed
      (`SlotIndex: 10101` and `SlotIndex:10101` both work).
    * Rows are separated by a blank line (`\\n\\n`).
    * Because `:` is reserved as the key/value separator, times use `.`
      (e.g. `07.25` or `07.25.00`). 24-hour `HHMM` and `HHMMSS` strings
      are also accepted.
    * Lines whose key is not a known column name are ignored, as are
      blocks that don't contain a parseable `Date`.
  """

  @column_to_attribute %{
    # English (workbook) labels
    "SlotIndex" => :slot_index,
    "Date" => :date,
    "Planned Start" => :planned_start,
    "Program Code" => :program_code,
    "Program Name" => :program_name,
    "Break #" => :break_number,
    "Break Type" => :break_type,
    "Position" => :position,
    "Duration (s)" => :duration_seconds,
    "Rate Card" => :rate_card,
    "Base Price" => :base_price,
    "Currency" => :currency,
    "Status" => :status,

    # Croatian aliases
    "Šifra slota" => :slot_index,
    "Datum" => :date,
    "Planirani početak" => :planned_start,
    "Šifra programa" => :program_code,
    "Naziv programa" => :program_name,
    "Broj bloka" => :break_number,
    "Vrsta bloka" => :break_type,
    "Pozicija" => :position,
    "Trajanje" => :duration_seconds,
    "Trajanje (s)" => :duration_seconds,
    "Cjenik" => :rate_card,
    "Cijena" => :base_price,
    "Osnovna cijena" => :base_price,
    "Valuta" => :currency
  }

  @doc """
  Parse the given text and return `{:ok, [row_map]}` or `{:error, reason}`.
  """
  @spec parse(String.t()) :: {:ok, [map()]} | {:error, term()}
  def parse(text) when is_binary(text) do
    case split_blocks(text) do
      [] -> {:error, :empty}
      blocks -> {:ok, Enum.flat_map(blocks, &parse_block/1)}
    end
  end

  def parse(_), do: {:error, :invalid_input}

  defp split_blocks(text) do
    text
    |> String.replace("\r\n", "\n")
    |> String.split(~r/\n[ \t]*\n+/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp parse_block(block) do
    attrs =
      block
      |> String.split("\n", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
      |> Enum.reduce(default_attrs(), &merge_pair/2)

    case attrs do
      %{date: %Date{}} -> [attrs]
      _ -> []
    end
  end

  defp default_attrs do
    Map.new(@column_to_attribute, fn {_label, attr} -> {attr, nil} end)
  end

  defp merge_pair(line, acc) do
    case String.split(line, ":", parts: 2) do
      [key, value] ->
        case Map.fetch(@column_to_attribute, String.trim(key)) do
          {:ok, attr} -> Map.put(acc, attr, cast(attr, String.trim(value)))
          :error -> acc
        end

      _ ->
        acc
    end
  end

  defp cast(_attr, ""), do: nil

  defp cast(:date, value), do: parse_date(value)

  defp cast(:planned_start, value), do: parse_time(value)

  defp cast(:duration_seconds, value) do
    case Integer.parse(value) do
      {n, _} -> n
      :error -> nil
    end
  end

  defp cast(:base_price, value) do
    case Decimal.parse(value) do
      {d, _} -> d
      :error -> nil
    end
  end

  defp cast(_attr, value), do: value

  defp parse_date(value) do
    case Date.from_iso8601(value) do
      {:ok, d} -> d
      _ -> nil
    end
  end

  defp parse_time(value) do
    cond do
      String.contains?(value, ".") ->
        case String.split(value, ".") do
          [h, m] -> build_time(h, m, "0")
          [h, m, s] -> build_time(h, m, s)
          _ -> nil
        end

      String.match?(value, ~r/^\d{4}$/) ->
        build_time(String.slice(value, 0, 2), String.slice(value, 2, 2), "0")

      String.match?(value, ~r/^\d{6}$/) ->
        build_time(
          String.slice(value, 0, 2),
          String.slice(value, 2, 2),
          String.slice(value, 4, 2)
        )

      true ->
        nil
    end
  end

  defp build_time(h, m, s) do
    with {hh, ""} <- Integer.parse(h),
         {mm, ""} <- Integer.parse(m),
         {ss, ""} <- Integer.parse(s),
         {:ok, time} <- Time.new(hh, mm, ss) do
      time
    else
      _ -> nil
    end
  end
end
