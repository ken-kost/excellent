defmodule ExcellentWeb.HomeLiveTest do
  use ExcellentWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Excellent.Slots.Slot
  require Ash.Query

  @workbook_path Path.expand("../../../workbook.xlsx", __DIR__)
  @croatian_workbook_path Path.expand("../../../samples/workbook_hrvatski.xlsx", __DIR__)
  @sample_text_path Path.expand("../../../sample_slots.txt", __DIR__)

  defp authenticated(conn) do
    header = "Basic " <> Base.encode64("admin:hrt123")
    Plug.Conn.put_req_header(conn, "authorization", header)
  end

  describe "auth gate" do
    test "anonymous visitor gets a 401 with a basic-auth challenge", %{conn: conn} do
      conn = get(conn, "/")
      assert conn.status == 401
      assert ["Basic" <> _] = get_resp_header(conn, "www-authenticate")
    end
  end

  describe "authenticated home" do
    setup %{conn: conn} do
      {:ok, conn: authenticated(conn)}
    end

    test "renders the page in Croatian", %{conn: conn} do
      {:ok, view, html} = live(conn, "/")
      assert html =~ "Raspored slotova"
      assert html =~ "Uvezi Excel dokument"
      rendered = render(view)
      assert rendered =~ "Sljedeći" or rendered =~ "Prethodni"
    end

    test "fixed bottom date navigator with prev/next buttons", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/")
      assert html =~ "fixed inset-x-0 bottom-0"
      assert html =~ ~s|phx-click="prev_week"|
      assert html =~ ~s|phx-click="next_week"|
      # week range label rendered (Croatian month name)
      assert Regex.match?(
               ~r/siječnja|veljače|ožujka|travnja|svibnja|lipnja|srpnja|kolovoza|rujna|listopada|studenoga|prosinca/,
               html
             )
    end

    test "date picker button has the colocated hook wired up", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/")
      assert html =~ ~s|id="open-date-picker"|
      assert html =~ ~s|phx-hook="ExcellentWeb.HomeLive.DatePicker"|
      assert html =~ ~s|id="selected-date"|
    end

    test "prev/next buttons patch the URL and advance by a week", %{conn: conn} do
      {:ok, view, _} = live(conn, "/")

      view |> element("[phx-click='prev_week']") |> render_click()

      last_week = Date.utc_today() |> Date.add(-7)
      assert_patched(view, "/?date=#{Date.to_iso8601(last_week)}")
    end

    test "loads the selected_date from the URL ?date= param", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/?date=2026-06-01")
      # 2026-06-01 is a Monday — week label spans Mon 1 to Sun 7 of June
      assert html =~ "1. – 7. lipnja 2026."
    end

    test "uploading the workbook fills the preview without persisting", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Excel dokument") |> render_click()

      file_input(view, "#workbook-upload", :workbook, [
        %{
          last_modified: 0,
          name: "workbook.xlsx",
          content: File.read!(@workbook_path),
          type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        }
      ])
      |> render_upload("workbook.xlsx")

      html = render_submit(element(view, "#workbook-upload"))
      assert html =~ "Pregled uvoza"
      assert html =~ "Morning Show"

      assert Ash.read!(Slot, authorize?: false) == []
    end

    test "uploading a Croatian-headers workbook fills the preview", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Excel dokument") |> render_click()

      file_input(view, "#workbook-upload", :workbook, [
        %{
          last_modified: 0,
          name: "workbook_hrvatski.xlsx",
          content: File.read!(@croatian_workbook_path),
          type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        }
      ])
      |> render_upload("workbook_hrvatski.xlsx")

      html = render_submit(element(view, "#workbook-upload"))
      assert html =~ "Pregled uvoza"
      assert html =~ "Morning Show"
      assert html =~ "Dnevnik"
      assert html =~ "Učitano 4 redaka."
    end

    test "preview shows 10 rows per page and paginates through 14 pages", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Excel dokument") |> render_click()

      file_input(view, "#workbook-upload", :workbook, [
        %{
          last_modified: 0,
          name: "workbook.xlsx",
          content: File.read!(@workbook_path),
          type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        }
      ])
      |> render_upload("workbook.xlsx")

      html = render_submit(element(view, "#workbook-upload"))

      # 140 rows total → 14 pages of 10
      assert html =~ "Pregled uvoza"
      assert html =~ "Stranica 1 od 14"
      assert html =~ "Prikazano: 10 od 140"

      # Preview section sits inside a max-w-7xl wrapper (full-width on desktop)
      assert Regex.match?(
               ~r/<div[^>]*max-w-7xl[^>]*>\s*<section[^>]*card[^"]*"[^>]*>\s*<div[^>]*card-body[^"]*"[^>]*>\s*<div[^>]*>\s*<h2[^>]*card-title[^"]*"[^>]*>\s*Pregled uvoza/s,
               html
             )

      # Page 1 has the first slot index "10101" but not e.g. one from much later in the file
      assert html =~ "10101"

      tbody_rows_count = fn html ->
        html
        |> String.split("<tbody")
        |> Enum.at(1)
        |> String.split("</tbody>")
        |> Enum.at(0)
        |> then(&Regex.scan(~r/<tr[\s>]/, &1))
        |> length()
      end

      assert tbody_rows_count.(html) == 10

      # Click next → page 2, still 10 rows
      html = view |> element("button[phx-click='preview_next_page']") |> render_click()
      assert html =~ "Stranica 2 od 14"
      assert tbody_rows_count.(html) == 10

      # Back to page 1
      html = view |> element("button[phx-click='preview_prev_page']") |> render_click()
      assert html =~ "Stranica 1 od 14"
    end

    test "Otkaži clears the preview without writing to the DB", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Excel dokument") |> render_click()

      file_input(view, "#workbook-upload", :workbook, [
        %{
          last_modified: 0,
          name: "workbook.xlsx",
          content: File.read!(@workbook_path),
          type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        }
      ])
      |> render_upload("workbook.xlsx")

      render_submit(element(view, "#workbook-upload"))

      html = view |> element("button", "Otkaži") |> render_click()
      refute html =~ "Pregled uvoza"
      assert Ash.read!(Slot, authorize?: false) == []
    end

    test "Objavi persists rows and they appear when the matching date is selected",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Excel dokument") |> render_click()

      file_input(view, "#workbook-upload", :workbook, [
        %{
          last_modified: 0,
          name: "workbook.xlsx",
          content: File.read!(@workbook_path),
          type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        }
      ])
      |> render_upload("workbook.xlsx")

      render_submit(element(view, "#workbook-upload"))
      view |> element("button", "Objavi") |> render_click()

      assert length(Ash.read!(Slot, authorize?: false)) == 140

      {:ok, _view, html} = live(conn, "/?date=2026-06-01")
      assert html =~ "Morning Show"
      assert html =~ ~s|href="/slots/|
    end

    test "re-importing the same workbook upserts by (date, slot_index) and resets closed slots",
         %{conn: conn} do
      # First publish — 140 rows in
      {:ok, view, _} = live(conn, "/")
      view |> element("button", "Uvezi Excel dokument") |> render_click()

      file_input(view, "#workbook-upload", :workbook, [
        %{
          last_modified: 0,
          name: "workbook.xlsx",
          content: File.read!(@workbook_path),
          type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        }
      ])
      |> render_upload("workbook.xlsx")

      render_submit(element(view, "#workbook-upload"))
      view |> element("button", "Objavi") |> render_click()

      assert length(Ash.read!(Slot, authorize?: false)) == 140

      # Close one slot — pick the Morning Show one (date 2026-06-01, slot_index 10101)
      [closed_slot] =
        Slot
        |> Ash.Query.filter(slot_index == "10101" and date == ^~D[2026-06-01])
        |> Ash.read!(authorize?: false)
        |> List.wrap()

      closed_slot
      |> Ash.Changeset.for_update(:close, %{}, authorize?: false)
      |> Ash.update!()

      assert Ash.get!(Slot, closed_slot.id, authorize?: false).status == "Closed"

      # Re-publish the same workbook — second time
      {:ok, view2, _} = live(conn, "/")
      view2 |> element("button", "Uvezi Excel dokument") |> render_click()

      file_input(view2, "#workbook-upload", :workbook, [
        %{
          last_modified: 0,
          name: "workbook.xlsx",
          content: File.read!(@workbook_path),
          type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        }
      ])
      |> render_upload("workbook.xlsx")

      render_submit(element(view2, "#workbook-upload"))
      view2 |> element("button", "Objavi") |> render_click()

      # Still only 140 rows — no duplicates
      assert length(Ash.read!(Slot, authorize?: false)) == 140

      # The previously-closed slot was overridden; status reset to imported value
      reloaded = Ash.get!(Slot, closed_slot.id, authorize?: false)
      assert reloaded.status == "Open"
    end

    test "renders 24 hour rows and all 7 weekday headers on an empty day", %{conn: conn} do
      # 2030-01-01 is a Tuesday → week is Mon 2029-12-31 .. Sun 2030-01-06
      {:ok, _view, html} = live(conn, "/?date=2030-01-01")

      # week header range
      assert html =~ "Tjedan 31.12. – 6.1."

      # all 24 hour labels rendered, none clipped
      for h <- 0..23 do
        label = :io_lib.format("~2..0B:00", [h]) |> IO.iodata_to_binary()
        assert html =~ label
      end

      # weekday-short labels for each day of the week
      for short <- ~w(pon uto sri čet pet sub ned) do
        assert html =~ short
      end

      # no pagination labels remain
      refute html =~ "Stranica 1 od"
      refute html =~ "Slobodno"
    end

    test "ignores stray ?page= query param (no pagination anymore)", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/?date=2030-01-01&page=6")
      assert html =~ "Tjedan"
      refute html =~ "Stranica"
    end

    test "blue Uvezi Text dokument button is shown next to the green one", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/")
      assert html =~ "Uvezi Excel dokument"
      assert html =~ "Uvezi Text dokument"
      assert html =~ "btn-blue-gradient"
      assert html =~ ~s|phx-click="toggle_text_import"|
    end

    test "clicking the blue button opens a textarea panel", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      html = view |> element("button", "Uvezi Text dokument") |> render_click()
      assert html =~ "Uvoz Text dokumenta"
      assert html =~ ~s|id="text-import"|
      assert html =~ ~s|name="text"|
    end

    test "the text panel exposes a file import button + hidden file input + hook",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      html = view |> element("button", "Uvezi Text dokument") |> render_click()

      assert html =~ "Učitaj iz datoteka"
      assert html =~ ~s|id="text-file-input"|
      assert html =~ ~s|type="file"|
      assert html =~ ~s|accept=".txt,text/plain"|
      assert html =~ ~s|multiple|
      assert html =~ ~s|phx-hook="ExcellentWeb.HomeLive.TextFileLoader"|
      # Button dispatches a click to the hidden file input
      assert html =~ ~s|dispatch|
      assert html =~ ~s|#text-file-input|
      assert html =~ ~s|click|
    end

    test "submitting valid text fills the preview without persisting", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Text dokument") |> render_click()

      text = File.read!(@sample_text_path)
      html = view |> form("#text-import", %{"text" => text}) |> render_submit()

      assert html =~ "Pregled uvoza"
      assert html =~ "Morning Show"
      assert html =~ "Evening News"
      refute html =~ "Uvoz Text dokumenta"
      assert Ash.read!(Slot, authorize?: false) == []
    end

    test "submitting text without any parseable rows shows an error and keeps the panel open",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Text dokument") |> render_click()

      html =
        view
        |> form("#text-import", %{"text" => "Bogus: hello\nOther: world"})
        |> render_submit()

      assert html =~ "Uvoz Text dokumenta"
      assert html =~ "Tekst ne sadrži ispravne retke."
      refute html =~ "Pregled uvoza"
    end

    test "submitting key-value text with spaces after the colon fills the preview",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Text dokument") |> render_click()

      text = """
      SlotIndex: 99001
      Date: 2026-06-01
      Planned Start: 09.00
      Program Name: Spaced Out Show
      Status: Open
      """

      html = view |> form("#text-import", %{"text" => text}) |> render_submit()

      assert html =~ "Pregled uvoza"
      assert html =~ "Spaced Out Show"
      assert html =~ "99001"
      refute html =~ "Uvoz Text dokumenta"
    end

    test "Otkaži clears a text-imported preview without writing to the DB", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Text dokument") |> render_click()

      text = File.read!(@sample_text_path)
      view |> form("#text-import", %{"text" => text}) |> render_submit()

      html = view |> element("button", "Otkaži") |> render_click()
      refute html =~ "Pregled uvoza"
      assert Ash.read!(Slot, authorize?: false) == []
    end

    test "Objavi persists rows imported from text", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Text dokument") |> render_click()

      text = File.read!(@sample_text_path)
      view |> form("#text-import", %{"text" => text}) |> render_submit()
      view |> element("button", "Objavi") |> render_click()

      assert length(Ash.read!(Slot, authorize?: false)) == 5

      {:ok, _view, html} = live(conn, "/?date=2026-06-01")
      assert html =~ "Morning Show"
    end

    test "purple Uvezi Uzorak button is shown next to the green and blue ones",
         %{conn: conn} do
      {:ok, _view, html} = live(conn, "/")
      assert html =~ "Uvezi Uzorak"
      assert html =~ "btn-purple-gradient"
      assert html =~ ~s|phx-click="toggle_samples"|
    end

    test "clicking the purple button reveals the samples panel with tiles + drop zone",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      html = view |> element("button", "Uvezi Uzorak") |> render_click()

      assert html =~ "Uzorci"
      assert html =~ ~s|id="samples-panel"|
      assert html =~ ~s|id="sample-drop-zone"|
      assert html =~ ~s|phx-hook="ExcellentWeb.HomeLive.SampleDropZone"|
      assert html =~ ~s|phx-hook="ExcellentWeb.HomeLive.SampleDraggable"|
      assert html =~ ~s|draggable="true"|

      # All 10 shipped samples appear in the panel
      assert html =~ "hrvatski_uzorak.txt"
      assert html =~ "workbook_hrvatski.xlsx"
      assert html =~ "workbook_mjesovito.xlsx"

      for n <- 1..7 do
        assert html =~ "day_#{n}_"
      end
    end

    test "clicking a sample tile loads the parsed rows into the preview",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Uzorak") |> render_click()

      html =
        view
        |> element(~s|button[phx-value-name="hrvatski_uzorak.txt"]|)
        |> render_click()

      assert html =~ "Pregled uvoza"
      assert html =~ "Hrvatska emisija"
      refute html =~ ~s|id="samples-panel"|
      assert Ash.read!(Slot, authorize?: false) == []
    end

    test "dropping an .xlsx sample loads the workbook rows into the preview",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Uzorak") |> render_click()

      html = render_hook(view, "import_sample", %{"name" => "workbook_hrvatski.xlsx"})

      assert html =~ "Pregled uvoza"
      assert html =~ "Učitano"
      refute html =~ ~s|id="samples-panel"|
    end

    test "import_sample with a malicious filename flashes an error",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button", "Uvezi Uzorak") |> render_click()

      html = render_hook(view, "import_sample", %{"name" => "../mix.exs"})

      assert html =~ "Nije moguće učitati uzorak."
      refute html =~ "Pregled uvoza"
    end
  end
end
