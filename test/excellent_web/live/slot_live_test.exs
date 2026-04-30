defmodule ExcellentWeb.SlotLiveTest do
  use ExcellentWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Excellent.Slots.Slot

  defp authenticated(conn) do
    header = "Basic " <> Base.encode64("admin:hrt123")
    Plug.Conn.put_req_header(conn, "authorization", header)
  end

  defp create_slot! do
    Ash.Seed.seed!(Slot, %{
      slot_index: "10101",
      date: ~D[2026-06-01],
      planned_start: ~T[07:25:00],
      program_code: "MORN-SHOW",
      program_name: "Morning Show",
      break_type: "PreRoll",
      duration_seconds: 15,
      currency: "EUR",
      status: "Open",
      base_price: Decimal.new("600")
    })
  end

  test "anonymous visit to /slots/:id gets a 401 with a basic-auth challenge", %{conn: conn} do
    slot = create_slot!()
    conn = get(conn, "/slots/#{slot.id}")
    assert conn.status == 401
    assert ["Basic" <> _] = get_resp_header(conn, "www-authenticate")
  end

  describe "authenticated slot page" do
    setup %{conn: conn} do
      {:ok, conn: authenticated(conn)}
    end

    test "renders slot details in Croatian", %{conn: conn} do
      slot = create_slot!()
      {:ok, _view, html} = live(conn, "/slots/#{slot.id}")
      assert html =~ "Morning Show"
      assert html =~ "Detalji slota"
      assert html =~ "Zatvori slot"
      assert html =~ "Natrag na raspored"
    end

    test "Zatvori slot updates status to Closed", %{conn: conn} do
      slot = create_slot!()
      {:ok, view, _html} = live(conn, "/slots/#{slot.id}")

      html = view |> element("button", "Zatvori slot") |> render_click()
      assert html =~ "Zatvoren"
      assert html =~ "Slot je zatvoren."
      assert html =~ "badge-error"

      reloaded = Ash.get!(Slot, slot.id)
      assert reloaded.status == "Closed"
    end

    test "missing slot redirects to home with flash", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/", flash: flash}}} =
               live(conn, "/slots/00000000-0000-0000-0000-000000000000")

      assert flash["error"] =~ "Slot nije pronađen"
    end
  end
end
