defmodule Excellent.Slots.WorkbookImporter do
  @moduledoc """
  Parses a TV broadcast slot schedule XLSX workbook into row maps suitable for
  bulk-creating `Excellent.Slots.Slot` records.

  The workbook has metadata rows at the top followed by a header row whose
  cells name the columns. Both English headers (`SlotIndex`, `Date`, …) and
  their Croatian equivalents (`Šifra slota`, `Datum`, …) are accepted, and the
  two can be mixed within the same header row. Data rows follow the header
  until the sheet ends or a fully blank row is encountered.
  """

  @column_to_attribute %{
    # English headers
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
  Parse the XLSX file at `path` and return `{:ok, [row_map]}` or `{:error, reason}`.
  """
  @spec parse(Path.t()) :: {:ok, [map()]} | {:error, term()}
  def parse(path) do
    with {:ok, package} <- XlsxReader.open(path),
         [first_sheet | _] <- XlsxReader.sheet_names(package),
         {:ok, rows} <- XlsxReader.sheet(package, first_sheet, number_type: Decimal) do
      {:ok, rows |> drop_until_header() |> rows_to_attrs()}
    else
      [] -> {:error, :no_sheets}
      {:error, _} = err -> err
    end
  end

  defp drop_until_header(rows) do
    rows
    |> Enum.drop_while(fn row -> not header_row?(row) end)
    |> case do
      [header | data] -> {header, data}
      [] -> {nil, []}
    end
  end

  defp header_row?(row) when is_list(row) do
    Enum.any?(row, fn cell -> Map.has_key?(@column_to_attribute, to_string(cell)) end)
  end

  defp header_row?(_), do: false

  defp rows_to_attrs({nil, _}), do: []

  defp rows_to_attrs({header, data}) do
    attribute_index =
      header
      |> Enum.with_index()
      |> Enum.flat_map(fn {label, index} ->
        case Map.fetch(@column_to_attribute, to_string(label)) do
          {:ok, attr} -> [{index, attr}]
          :error -> []
        end
      end)

    data
    |> Enum.reject(&blank_row?/1)
    |> Enum.flat_map(fn row -> build_attrs(row, attribute_index) end)
  end

  defp blank_row?(row), do: Enum.all?(row, &blank_cell?/1)

  defp blank_cell?(nil), do: true
  defp blank_cell?(""), do: true
  defp blank_cell?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank_cell?(_), do: false

  defp build_attrs(row, attribute_index) do
    attrs =
      attribute_index
      |> Enum.reduce(%{}, fn {index, attr}, acc ->
        Map.put(acc, attr, cast(attr, Enum.at(row, index)))
      end)

    case attrs do
      %{date: %Date{}} -> [attrs]
      _ -> []
    end
  end

  defp cast(_attr, nil), do: nil
  defp cast(_attr, ""), do: nil

  defp cast(:date, %Date{} = d), do: d
  defp cast(:date, value) when is_binary(value), do: parse_date(value)

  defp cast(:planned_start, %Time{} = t), do: t
  defp cast(:planned_start, %NaiveDateTime{} = ndt), do: NaiveDateTime.to_time(ndt)
  defp cast(:planned_start, value) when is_binary(value), do: parse_time(value)

  defp cast(:duration_seconds, %Decimal{} = d), do: Decimal.to_integer(d)
  defp cast(:duration_seconds, value) when is_integer(value), do: value
  defp cast(:duration_seconds, value) when is_float(value), do: trunc(value)

  defp cast(:duration_seconds, value) when is_binary(value) do
    case Integer.parse(String.trim(value)) do
      {n, _} -> n
      :error -> nil
    end
  end

  defp cast(:base_price, %Decimal{} = d), do: d
  defp cast(:base_price, value) when is_integer(value), do: Decimal.new(value)
  defp cast(:base_price, value) when is_float(value), do: Decimal.from_float(value)

  defp cast(:base_price, value) when is_binary(value) do
    case Decimal.parse(String.trim(value)) do
      {d, _} -> d
      :error -> nil
    end
  end

  defp cast(_attr, value) when is_binary(value), do: String.trim(value)
  defp cast(_attr, value), do: to_string(value)

  defp parse_date(value) do
    case Date.from_iso8601(value) do
      {:ok, d} -> d
      _ -> nil
    end
  end

  defp parse_time(value) do
    case Regex.run(~r/^\s*(\d{1,2}):(\d{2})(?::(\d{2}))?\s*$/, value) do
      [_, h, m] ->
        build_time(h, m, "0")

      [_, h, m, s] ->
        build_time(h, m, s)

      _ ->
        nil
    end
  end

  defp build_time(h, m, s) do
    with {hh, ""} <- Integer.parse(h),
         {mm, ""} <- Integer.parse(m),
         {ss, ""} <- Integer.parse(s),
         {:ok, t} <- Time.new(hh, mm, ss) do
      t
    else
      _ -> nil
    end
  end
end
