defmodule Excellent.Slots.SamplesTest do
  use ExUnit.Case, async: true

  alias Excellent.Slots.Samples

  describe "list/0" do
    test "lists every shipped sample as a typed entry" do
      entries = Samples.list()
      names = Enum.map(entries, & &1.name)

      for expected <- ~w(
            day_1_2026-04-28.txt
            day_2_2026-04-29.txt
            day_3_2026-04-30.txt
            day_4_2026-05-01.txt
            day_5_2026-05-02.txt
            day_6_2026-05-03.txt
            day_7_2026-05-04.txt
            hrvatski_uzorak.txt
            workbook_hrvatski.xlsx
            workbook_mjesovito.xlsx
          ) do
        assert expected in names
      end
    end

    test "tags .txt files as :text and .xlsx files as :workbook" do
      by_name = Map.new(Samples.list(), &{&1.name, &1})

      assert by_name["hrvatski_uzorak.txt"].type == :text
      assert by_name["hrvatski_uzorak.txt"].ext == ".txt"

      assert by_name["workbook_hrvatski.xlsx"].type == :workbook
      assert by_name["workbook_hrvatski.xlsx"].ext == ".xlsx"
    end

    test "carries a positive byte size for each entry" do
      assert Enum.all?(Samples.list(), fn entry -> is_integer(entry.size) and entry.size > 0 end)
    end

    test "returns entries sorted alphabetically by name" do
      names = Samples.list() |> Enum.map(& &1.name)
      assert names == Enum.sort(names)
    end
  end

  describe "read_and_parse/1" do
    test "parses a .txt sample via TextImporter" do
      assert {:ok, rows} = Samples.read_and_parse("hrvatski_uzorak.txt")
      assert length(rows) == 3
      assert Enum.at(rows, 0).program_name == "Hrvatska emisija"
    end

    test "parses an .xlsx sample via WorkbookImporter" do
      assert {:ok, rows} = Samples.read_and_parse("workbook_hrvatski.xlsx")
      assert is_list(rows)
      assert rows != []
      assert Enum.all?(rows, fn row -> match?(%Date{}, row.date) end)
    end

    test "rejects path traversal" do
      assert {:error, _} = Samples.read_and_parse("../mix.exs")
      assert {:error, _} = Samples.read_and_parse("../../etc/passwd")
    end

    test "rejects absolute paths" do
      assert {:error, _} = Samples.read_and_parse("/etc/passwd")
    end

    test "rejects dotfiles" do
      assert {:error, :invalid_name} = Samples.read_and_parse(".secret.txt")
    end

    test "rejects files with unsupported extensions" do
      assert {:error, :unsupported_extension} = Samples.read_and_parse("workbook.csv")
      assert {:error, :unsupported_extension} = Samples.read_and_parse("readme.md")
    end

    test "returns :not_found for a missing but otherwise-valid name" do
      assert {:error, :not_found} = Samples.read_and_parse("does_not_exist.txt")
    end

    test "rejects non-binary input" do
      assert {:error, :invalid_name} = Samples.read_and_parse(nil)
      assert {:error, :invalid_name} = Samples.read_and_parse(123)
    end
  end
end
