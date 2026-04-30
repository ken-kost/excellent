defmodule ExcellentWeb.SlotLive do
  use ExcellentWeb, :live_view

  alias Excellent.Slots.Slot

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    Gettext.put_locale(ExcellentWeb.Gettext, "hr")

    case Ash.get(Slot, id) do
      {:ok, slot} ->
        {:ok, assign(socket, slot: slot, closing?: false)}

      {:error, _} ->
        {:ok,
         socket
         |> put_flash(:error, gettext("Slot nije pronađen."))
         |> push_navigate(to: ~p"/")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto w-full max-w-3xl space-y-6 px-4 pb-16 pt-6 sm:px-6 lg:pt-10">
        <.link
          navigate={~p"/"}
          class="link link-hover text-sm text-base-content/70 inline-flex items-center gap-1"
        >
          <.icon name="hero-arrow-left" class="size-4" /> {gettext("Natrag na raspored")}
        </.link>

        <header class="space-y-2">
          <div class="flex items-center gap-3 flex-wrap">
            <h1 class="text-2xl font-bold sm:text-3xl">
              {@slot.program_name || gettext("Slot")}
            </h1>
            <span class={["badge", status_badge_class(@slot.status)]}>
              {status_label(@slot.status)}
            </span>
          </div>
          <p class="text-base-content/70 text-sm">
            {format_long_date(@slot.date)} · {format_time(@slot.planned_start)}
          </p>
        </header>

        <section class="card bg-base-100 border border-base-300 shadow-sm">
          <div class="card-body gap-4">
            <h2 class="card-title">{gettext("Detalji slota")}</h2>
            <dl class="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <.detail label={gettext("Šifra slota")} value={@slot.slot_index} />
              <.detail label={gettext("Šifra programa")} value={@slot.program_code} />
              <.detail label={gettext("Datum")} value={format_long_date(@slot.date)} />
              <.detail label={gettext("Planirani početak")} value={format_time(@slot.planned_start)} />
              <.detail label={gettext("Vrsta bloka")} value={@slot.break_type} />
              <.detail label={gettext("Broj bloka")} value={@slot.break_number} />
              <.detail label={gettext("Pozicija")} value={@slot.position} />
              <.detail label={gettext("Trajanje (s)")} value={@slot.duration_seconds} />
              <.detail label={gettext("Cjenik")} value={@slot.rate_card} />
              <.detail
                label={gettext("Cijena")}
                value={format_price(@slot.base_price, @slot.currency)}
              />
              <.detail label={gettext("Status")} value={status_label(@slot.status)} />
            </dl>
          </div>
        </section>

        <section class="flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
          <button
            type="button"
            class="btn btn-error w-full sm:w-auto"
            phx-click="close_slot"
            disabled={@closing? or @slot.status == "Closed"}
          >
            <%= if @closing? do %>
              <span class="loading loading-spinner loading-sm"></span>
              {gettext("Zatvaram…")}
            <% else %>
              <.icon name="hero-lock-closed" class="size-4" />
              {gettext("Zatvori slot")}
            <% end %>
          </button>
        </section>
      </div>
    </Layouts.app>
    """
  end

  attr :label, :string, required: true
  attr :value, :any, required: true

  defp detail(assigns) do
    ~H"""
    <div>
      <dt class="text-xs uppercase tracking-wide text-base-content/60">{@label}</dt>
      <dd class="mt-0.5 text-sm font-medium">{display(@value)}</dd>
    </div>
    """
  end

  @impl true
  def handle_event("close_slot", _params, socket) do
    socket = assign(socket, closing?: true)

    case socket.assigns.slot
         |> Ash.Changeset.for_update(:close, %{})
         |> Ash.update() do
      {:ok, slot} ->
        {:noreply,
         socket
         |> assign(slot: slot, closing?: false)
         |> put_flash(:info, gettext("Slot je zatvoren."))}

      {:error, _} ->
        {:noreply,
         socket
         |> assign(closing?: false)
         |> put_flash(:error, gettext("Zatvaranje nije uspjelo."))}
    end
  end

  ## Helpers

  defp display(nil), do: "—"
  defp display(""), do: "—"
  defp display(%Decimal{} = d), do: Decimal.to_string(d, :normal)
  defp display(value), do: to_string(value)

  defp format_time(nil), do: "—"
  defp format_time(%Time{} = t), do: Calendar.strftime(t, "%H:%M")

  defp format_price(nil, _), do: "—"

  defp format_price(%Decimal{} = d, currency),
    do: "#{Decimal.to_string(d, :normal)} #{currency || ""}" |> String.trim()

  @hr_months %{
    1 => "siječnja",
    2 => "veljače",
    3 => "ožujka",
    4 => "travnja",
    5 => "svibnja",
    6 => "lipnja",
    7 => "srpnja",
    8 => "kolovoza",
    9 => "rujna",
    10 => "listopada",
    11 => "studenoga",
    12 => "prosinca"
  }

  defp format_long_date(nil), do: "—"

  defp format_long_date(%Date{} = d),
    do: "#{d.day}. #{Map.fetch!(@hr_months, d.month)} #{d.year}."

  defp status_badge_class("Open"), do: "badge-success"
  defp status_badge_class("Booked"), do: "badge-info"
  defp status_badge_class("Reserved"), do: "badge-warning"
  defp status_badge_class("Closed"), do: "badge-error"
  defp status_badge_class("Cancelled"), do: "badge-error"
  defp status_badge_class(_), do: "badge-ghost"

  defp status_label("Open"), do: gettext("Otvoren")
  defp status_label("Booked"), do: gettext("Rezerviran")
  defp status_label("Reserved"), do: gettext("Rezerviran")
  defp status_label("Closed"), do: gettext("Zatvoren")
  defp status_label("Cancelled"), do: gettext("Otkazan")
  defp status_label(other), do: to_string(other)
end
