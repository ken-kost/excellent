defmodule Excellent.Slots.TextImporterTest do
  use ExUnit.Case, async: true

  alias Excellent.Slots.TextImporter

  @sample_path Path.expand("../../../sample_slots.txt", __DIR__)
  @croatian_sample_path Path.expand("../../../samples/hrvatski_uzorak.txt", __DIR__)

  describe "parse/1" do
    test "parses one block of Column: value pairs into a single row" do
      text = """
      SlotIndex: 10101
      Date: 2026-06-01
      Planned Start: 07.25
      Program Code: MORN-SHOW
      Program Name: Morning Show
      Break #: 1
      Break Type: Standard
      Position: 1
      Duration (s): 15
      Rate Card: Premium
      Base Price: 600
      Currency: EUR
      Status: Open
      """

      assert {:ok, [row]} = TextImporter.parse(text)

      assert row.slot_index == "10101"
      assert row.date == ~D[2026-06-01]
      assert row.planned_start == ~T[07:25:00]
      assert row.program_code == "MORN-SHOW"
      assert row.program_name == "Morning Show"
      assert row.break_number == "1"
      assert row.break_type == "Standard"
      assert row.position == "1"
      assert row.duration_seconds == 15
      assert row.rate_card == "Premium"
      assert Decimal.equal?(row.base_price, Decimal.new("600"))
      assert row.currency == "EUR"
      assert row.status == "Open"
    end

    test "blank lines split blocks into separate rows" do
      text = """
      SlotIndex: 10101
      Date: 2026-06-01
      Planned Start: 07.25
      Program Name: Morning Show

      SlotIndex: 10102
      Date: 2026-06-01
      Planned Start: 07.26
      Program Name: Morning Show

      SlotIndex: 20201
      Date: 2026-06-02
      Planned Start: 18.45
      Program Name: Evening News
      """

      assert {:ok, rows} = TextImporter.parse(text)
      assert Enum.map(rows, & &1.slot_index) == ["10101", "10102", "20201"]
      assert Enum.map(rows, & &1.date) == [~D[2026-06-01], ~D[2026-06-01], ~D[2026-06-02]]
    end

    test "accepts no space, single space, and multiple spaces after the colon" do
      text = """
      SlotIndex:10101
      Date: 2026-06-01
      Planned Start:   07.25
      Program Name:Morning Show
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.slot_index == "10101"
      assert row.date == ~D[2026-06-01]
      assert row.planned_start == ~T[07:25:00]
      assert row.program_name == "Morning Show"
    end

    test "accepts whitespace before the colon and around the value" do
      text = """
      SlotIndex   :   10101
      Date :2026-06-01
      Program Name :   Morning Show\s\s
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.slot_index == "10101"
      assert row.date == ~D[2026-06-01]
      assert row.program_name == "Morning Show"
    end

    test "the order of pairs within a block does not matter" do
      text = """
      Status: Open
      Program Name: Morning Show
      Date: 2026-06-01
      SlotIndex: 10101
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.slot_index == "10101"
      assert row.date == ~D[2026-06-01]
      assert row.status == "Open"
      assert row.program_name == "Morning Show"
    end

    test "accepts HHMM and HHMMSS time formats" do
      text = """
      SlotIndex: A
      Date: 2026-06-01
      Planned Start: 0725

      SlotIndex: B
      Date: 2026-06-01
      Planned Start: 072530
      """

      assert {:ok, [a, b]} = TextImporter.parse(text)
      assert a.planned_start == ~T[07:25:00]
      assert b.planned_start == ~T[07:25:30]
    end

    test "tolerates Windows-style line endings" do
      text =
        "SlotIndex: 10101\r\nDate: 2026-06-01\r\n\r\nSlotIndex: 10102\r\nDate: 2026-06-02\r\n"

      assert {:ok, rows} = TextImporter.parse(text)
      assert Enum.map(rows, & &1.slot_index) == ["10101", "10102"]
    end

    test "blocks separated by blank lines that contain only spaces are still split" do
      text =
        "SlotIndex: 10101\nDate: 2026-06-01\n   \nSlotIndex: 10102\nDate: 2026-06-02\n"

      assert {:ok, rows} = TextImporter.parse(text)
      assert Enum.map(rows, & &1.slot_index) == ["10101", "10102"]
    end

    test "skips blocks without a parseable date" do
      text = """
      SlotIndex: 10101
      Date: not-a-date
      Program Name: Bad Row

      SlotIndex: 10102
      Date: 2026-06-01
      Program Name: Good Row
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.slot_index == "10102"
      assert row.program_name == "Good Row"
    end

    test "skips blocks that have no Date pair at all" do
      text = """
      SlotIndex: 10101
      Program Name: No Date Row
      """

      assert {:ok, []} = TextImporter.parse(text)
    end

    test "ignores lines whose key is not a known column" do
      text = """
      SlotIndex: 10101
      Date: 2026-06-01
      Bogus: hello
      Program Name: Morning Show
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.slot_index == "10101"
      assert row.program_name == "Morning Show"
      refute Map.has_key?(row, :bogus)
    end

    test "ignores lines without a colon" do
      text = """
      SlotIndex: 10101
      Date: 2026-06-01
      this is just a stray line
      Program Name: Morning Show
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.slot_index == "10101"
      assert row.program_name == "Morning Show"
    end

    test "values containing a stray colon keep everything after the first colon" do
      text = """
      SlotIndex: 10101
      Date: 2026-06-01
      Program Name: Morning: Show
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.program_name == "Morning: Show"
    end

    test "returns :empty for empty or whitespace-only input" do
      assert {:error, :empty} = TextImporter.parse("")
      assert {:error, :empty} = TextImporter.parse("   \n\n   ")
    end

    test "returns :invalid_input for non-binary input" do
      assert {:error, :invalid_input} = TextImporter.parse(123)
    end

    test "accepts Croatian column names instead of English" do
      text = """
      Šifra slota: 70701
      Datum: 2026-04-30
      Planirani početak: 14.30
      Šifra programa: HRV-PROG
      Naziv programa: Hrvatska emisija
      Broj bloka: 3
      Vrsta bloka: Premium
      Pozicija: 2
      Trajanje: 30
      Cjenik: Top
      Cijena: 1500
      Valuta: EUR
      Status: Open
      """

      assert {:ok, [row]} = TextImporter.parse(text)

      assert row.slot_index == "70701"
      assert row.date == ~D[2026-04-30]
      assert row.planned_start == ~T[14:30:00]
      assert row.program_code == "HRV-PROG"
      assert row.program_name == "Hrvatska emisija"
      assert row.break_number == "3"
      assert row.break_type == "Premium"
      assert row.position == "2"
      assert row.duration_seconds == 30
      assert row.rate_card == "Top"
      assert Decimal.equal?(row.base_price, Decimal.new("1500"))
      assert row.currency == "EUR"
      assert row.status == "Open"
    end

    test "accepts the Croatian 'Trajanje (s)' alias for duration" do
      text = """
      Šifra slota: A
      Datum: 2026-04-30
      Trajanje (s): 45
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.duration_seconds == 45
    end

    test "accepts the Croatian 'Osnovna cijena' alias for base price" do
      text = """
      Šifra slota: A
      Datum: 2026-04-30
      Osnovna cijena: 1234.50
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert Decimal.equal?(row.base_price, Decimal.new("1234.50"))
    end

    test "allows mixing English and Croatian column names within one block" do
      text = """
      SlotIndex: MIX-1
      Datum: 2026-04-30
      Planned Start: 09.15
      Naziv programa: Mješoviti unos
      Status: Booked
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.slot_index == "MIX-1"
      assert row.date == ~D[2026-04-30]
      assert row.planned_start == ~T[09:15:00]
      assert row.program_name == "Mješoviti unos"
      assert row.status == "Booked"
    end

    test "supports multiple blocks of Croatian rows separated by blank lines" do
      text = """
      Šifra slota: HR-1
      Datum: 2026-05-01
      Naziv programa: Prvi

      Šifra slota: HR-2
      Datum: 2026-05-02
      Naziv programa: Drugi

      Šifra slota: HR-3
      Datum: 2026-05-03
      Naziv programa: Treći
      """

      assert {:ok, rows} = TextImporter.parse(text)
      assert Enum.map(rows, & &1.slot_index) == ["HR-1", "HR-2", "HR-3"]
      assert Enum.map(rows, & &1.program_name) == ["Prvi", "Drugi", "Treći"]
    end

    test "the later occurrence of a column wins, regardless of language" do
      text = """
      Šifra slota: FIRST
      SlotIndex: SECOND
      Datum: 2026-04-30
      """

      assert {:ok, [row]} = TextImporter.parse(text)
      assert row.slot_index == "SECOND"
    end

    test "parses the shipped Croatian sample_slots file" do
      text = File.read!(@croatian_sample_path)
      assert {:ok, rows} = TextImporter.parse(text)
      assert length(rows) == 3

      [first, second, third] = rows

      assert first.slot_index == "90901"
      assert first.date == ~D[2026-04-30]
      assert first.planned_start == ~T[14:30:00]
      assert first.program_name == "Hrvatska emisija"
      assert first.break_type == "Premium"
      assert first.duration_seconds == 30
      assert Decimal.equal?(first.base_price, Decimal.new("1500"))
      assert first.status == "Open"

      assert second.program_name == "Dnevnik"
      assert second.duration_seconds == 45
      assert second.status == "Booked"

      assert third.program_name == "Noćna emisija"
      assert Decimal.equal?(third.base_price, Decimal.new("950"))
      assert third.status == "Reserved"
    end

    test "parses the shipped sample_slots.txt" do
      text = File.read!(@sample_path)
      assert {:ok, rows} = TextImporter.parse(text)
      assert length(rows) == 5

      [first | _] = rows
      assert first.slot_index == "10101"
      assert first.date == ~D[2026-06-01]
      assert first.planned_start == ~T[07:25:00]
      assert first.program_name == "Morning Show"
      assert Decimal.equal?(first.base_price, Decimal.new("600"))
      assert first.currency == "EUR"
      assert first.status == "Open"

      last = List.last(rows)
      assert last.slot_index == "20202"
      assert last.date == ~D[2026-06-02]
      assert last.status == "Reserved"
    end
  end
end
