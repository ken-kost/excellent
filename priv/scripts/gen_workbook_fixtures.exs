alias Elixlsx.{Sheet, Workbook}

defmodule WorkbookFixture do
  @rows [
    {"10101", "2026-06-01", "07:25", "MORN-SHOW", "Morning Show", 1, "Standard", 1, 15, "Premium",
     600, "EUR", "Open"},
    {"10102", "2026-06-01", "07:25", "MORN-SHOW", "Morning Show", 1, "Standard", 2, 30, "Premium",
     1200, "EUR", "Booked"},
    {"10201", "2026-06-02", "08:15", "COOK-FRND", "Cooking with Friends", 2, "Premium", 1, 20,
     "Top", 950, "EUR", "Reserved"},
    {"10301", "2026-06-03", "16:00", "VIJ-DAN", "Dnevnik", 1, "Premium", 1, 45, "Top", 1800, "EUR",
     "Open"}
  ]

  def write!(path, headers) do
    body =
      Enum.map(@rows, fn row ->
        row
        |> Tuple.to_list()
      end)

    metadata = [
      ["Schedule export"],
      ["Generated", "2026-04-28"],
      []
    ]

    sheet = %Sheet{
      name: "Slotovi",
      rows: metadata ++ [headers] ++ body
    }

    %Workbook{sheets: [sheet]}
    |> Elixlsx.write_to(path)

    IO.puts("Wrote #{path}")
  end
end

croatian = [
  "Šifra slota",
  "Datum",
  "Planirani početak",
  "Šifra programa",
  "Naziv programa",
  "Broj bloka",
  "Vrsta bloka",
  "Pozicija",
  "Trajanje (s)",
  "Cjenik",
  "Cijena",
  "Valuta",
  "Status"
]

mixed = [
  "Šifra slota",
  "Date",
  "Planirani početak",
  "Program Code",
  "Naziv programa",
  "Break #",
  "Vrsta bloka",
  "Position",
  "Trajanje",
  "Rate Card",
  "Osnovna cijena",
  "Currency",
  "Status"
]

base = Path.expand("../../samples", __DIR__)
File.mkdir_p!(base)

WorkbookFixture.write!(Path.join(base, "workbook_hrvatski.xlsx"), croatian)
WorkbookFixture.write!(Path.join(base, "workbook_mjesovito.xlsx"), mixed)
