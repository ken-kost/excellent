defmodule Excellent.Slots.WorkbookImporterTest do
  use ExUnit.Case, async: true

  alias Excellent.Slots.WorkbookImporter

  @workbook Path.expand("../../../workbook.xlsx", __DIR__)
  @croatian Path.expand("../../../samples/workbook_hrvatski.xlsx", __DIR__)
  @mixed Path.expand("../../../samples/workbook_mjesovito.xlsx", __DIR__)

  test "parses the shipped workbook into typed row maps" do
    assert {:ok, rows} = WorkbookImporter.parse(@workbook)
    assert length(rows) == 140

    [first | _] = rows
    assert first.slot_index == "10101"
    assert first.date == ~D[2026-06-01]
    assert first.planned_start == ~T[07:25:00]
    assert first.program_code == "MORN-SHOW"
    assert first.program_name == "Morning Show"
    assert first.duration_seconds == 15
    assert first.currency == "EUR"
    assert first.status == "Open"
    assert Decimal.equal?(first.base_price, Decimal.new("600"))
  end

  test "parses a workbook with Croatian column headers" do
    assert {:ok, rows} = WorkbookImporter.parse(@croatian)
    assert length(rows) == 4

    [first | _] = rows
    assert first.slot_index == "10101"
    assert first.date == ~D[2026-06-01]
    assert first.planned_start == ~T[07:25:00]
    assert first.program_name == "Morning Show"
    assert first.break_type == "Standard"
    assert first.duration_seconds == 15
    assert first.currency == "EUR"
    assert first.status == "Open"
    assert Decimal.equal?(first.base_price, Decimal.new("600"))

    last = List.last(rows)
    assert last.program_name == "Dnevnik"
    assert last.duration_seconds == 45
    assert Decimal.equal?(last.base_price, Decimal.new("1800"))
  end

  test "parses a workbook with mixed English and Croatian headers" do
    assert {:ok, rows} = WorkbookImporter.parse(@mixed)
    assert length(rows) == 4

    [first | _] = rows
    assert first.slot_index == "10101"
    assert first.date == ~D[2026-06-01]
    assert first.planned_start == ~T[07:25:00]
    assert first.program_code == "MORN-SHOW"
    assert first.program_name == "Morning Show"
    assert first.break_type == "Standard"
    assert first.duration_seconds == 15
    assert first.rate_card == "Premium"
    assert Decimal.equal?(first.base_price, Decimal.new("600"))
  end

  test "returns an error for missing files" do
    assert {:error, _} = WorkbookImporter.parse("does/not/exist.xlsx")
  end
end
