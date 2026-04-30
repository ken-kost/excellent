defmodule ExcellentWeb.HomeLive do
  use ExcellentWeb, :live_view

  alias Excellent.Slots.Samples
  alias Excellent.Slots.Slot
  alias Excellent.Slots.TextImporter
  alias Excellent.Slots.WorkbookImporter

  @max_upload 5_000_000
  @sortable_fields ~w(slot_index date planned_start program_code program_name break_number break_type position duration_seconds rate_card base_price currency status)
  @preview_page_size 10

  @impl true
  def mount(_params, _session, socket) do
    Gettext.put_locale(ExcellentWeb.Gettext, "hr")

    {:ok,
     socket
     |> assign(
       import_open?: false,
       text_import_open?: false,
       samples_open?: false,
       samples: Samples.list(),
       text_input: "",
       text_error: nil,
       preview_rows: [],
       preview_search: "",
       preview_sort: nil,
       preview_status_filter: nil,
       preview_page: 1,
       publishing?: false
     )
     |> allow_upload(:workbook,
       accept: ~w(.xlsx),
       max_file_size: @max_upload,
       max_entries: 1
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    date = parse_date_param(params["date"]) || Date.utc_today()
    week_days = week_days(date)
    slots = slots_for_week(week_days)

    {:noreply,
     assign(socket,
       selected_date: date,
       week_days: week_days,
       week_buckets: bucket_slots_by_hour(slots)
     )}
  end

  defp parse_date_param(nil), do: nil

  defp parse_date_param(value) when is_binary(value) do
    case Date.from_iso8601(value) do
      {:ok, d} -> d
      _ -> nil
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="mx-auto w-full max-w-5xl space-y-8 px-4 pt-6 sm:px-6 lg:pt-10">
        <header class="text-center space-y-2">
          <h1 class="text-2xl font-bold sm:text-3xl">{gettext("Raspored slotova")}</h1>
          <p class="text-base-content/70 text-sm">
            {gettext("Pregled rasporeda za odabrani dan i uvoz iz Excel dokumenta")}
          </p>
        </header>

        <section class="flex flex-col items-center gap-4">
          <div
            :if={
              @preview_rows == [] and not @import_open? and not @text_import_open? and
                not @samples_open?
            }
            class="flex flex-col gap-3 w-full sm:flex-row sm:w-auto sm:justify-center"
          >
            <button
              type="button"
              class="btn btn-lg btn-green-gradient w-full sm:w-56"
              phx-click="toggle_import"
            >
              {gettext("Uvezi Excel")}
            </button>
            <button
              type="button"
              class="btn btn-lg btn-blue-gradient w-full sm:w-56"
              phx-click="toggle_text_import"
            >
              {gettext("Uvezi Text")}
            </button>
            <button
              type="button"
              class="btn btn-lg btn-purple-gradient w-full sm:w-56"
              phx-click="toggle_samples"
            >
              {gettext("Uvezi Uzorak")}
            </button>
          </div>

          <.upload_panel :if={@import_open? and @preview_rows == []} uploads={@uploads} />
          <.text_panel
            :if={@text_import_open? and @preview_rows == []}
            text_input={@text_input}
            text_error={@text_error}
          />
          <.samples_panel :if={@samples_open? and @preview_rows == []} samples={@samples} />
        </section>
      </div>

      <div :if={@preview_rows != []} class="mx-auto w-full max-w-7xl px-0.5 pt-6 sm:px-2">
        <.preview_section
          rows={@preview_rows}
          search={@preview_search}
          sort={@preview_sort}
          status_filter={@preview_status_filter}
          status_options={status_options(@preview_rows)}
          page={@preview_page}
          publishing?={@publishing?}
        />
      </div>

      <div class="mx-auto w-full max-w-7xl px-0.5 pt-8 pb-32 sm:px-2">
        <section class="card bg-base-100 border border-base-300 shadow-sm">
          <div class="card-body gap-3 px-1 py-3 sm:px-2 sm:py-5">
            <div class="flex flex-wrap items-baseline justify-between gap-2">
              <h2 class="card-title text-base sm:text-lg">
                {gettext("Tjedan %{from} – %{to}",
                  from: format_short_day(List.first(@week_days)),
                  to: format_short_day(List.last(@week_days))
                )}
              </h2>
              <div class="flex items-center gap-2">
                <span class="badge badge-ghost">{format_weekday(@selected_date)}</span>
                <button
                  type="button"
                  class="btn btn-error btn-sm"
                  phx-click="delete_week"
                  data-confirm={
                    gettext("Obrisati sve slotove u tjednu %{from} – %{to}?",
                      from: format_short_day(List.first(@week_days)),
                      to: format_short_day(List.last(@week_days))
                    )
                  }
                >
                  {gettext("Obriši tjedan")}
                </button>
              </div>
            </div>

            <div class="overflow-x-auto">
              <div
                class="grid min-w-full"
                style="grid-template-columns: 3rem repeat(7, minmax(0, 1fr));"
              >
                <div></div>
                <%= for day <- @week_days do %>
                  <.day_header day={day} selected={day == @selected_date} />
                <% end %>

                <%= for hour <- 0..23 do %>
                  <div class="flex h-12 items-start justify-end pr-1.5 pt-0.5 font-mono text-[10px] leading-none text-base-content/60 border-t border-base-300/60">
                    {format_hour(hour)}
                  </div>
                  <%= for day <- @week_days do %>
                    <.hour_cell
                      day={day}
                      hour={hour}
                      slots={slots_at(@week_buckets, day, hour)}
                      selected={day == @selected_date}
                    />
                  <% end %>
                <% end %>
              </div>
            </div>
          </div>
        </section>
      </div>

      <.date_navigator selected_date={@selected_date} week_days={@week_days} />
    </Layouts.app>
    """
  end

  attr :day, Date, required: true
  attr :selected, :boolean, required: true

  defp day_header(assigns) do
    ~H"""
    <div class={[
      "px-1 py-1 text-center border-b border-base-300",
      not @selected && "hidden sm:block",
      @selected && "font-semibold"
    ]}>
      <div class="text-[11px] uppercase tracking-wide text-base-content/70 sm:text-xs">
        {format_weekday_short(@day)}
      </div>
      <div class="text-xs text-base-content/60 sm:text-sm">
        {@day.day}.{@day.month}.
      </div>
    </div>
    """
  end

  attr :day, Date, required: true
  attr :hour, :integer, required: true
  attr :slots, :list, required: true
  attr :selected, :boolean, required: true

  defp hour_cell(assigns) do
    ~H"""
    <div class={[
      "h-12 border-t border-l border-base-300/60 px-0.5 py-0.5 overflow-hidden",
      not @selected && "hidden sm:block",
      @slots == [] && "bg-base-200/30"
    ]}>
      <div :if={@slots != []} class="flex h-full flex-col gap-0.5">
        <%= for slot <- @slots do %>
          <.link
            navigate={~p"/slots/#{slot.id}"}
            class={[
              "group flex flex-col rounded border px-1 py-0.5 text-[11px] leading-tight overflow-hidden",
              slot_chip_class(slot.status)
            ]}
            title={slot_tooltip(slot)}
          >
            <span class="font-mono text-[9px] opacity-70">
              {format_time(slot.planned_start)}
            </span>
            <span class="truncate font-semibold group-hover:underline">
              {slot.program_name}
            </span>
          </.link>
        <% end %>
      </div>
    </div>
    """
  end

  attr :selected_date, Date, required: true
  attr :week_days, :list, required: true

  defp date_navigator(assigns) do
    ~H"""
    <nav class="fixed inset-x-0 bottom-0 z-30 border-t border-base-300 bg-base-100/95 backdrop-blur supports-[backdrop-filter]:bg-base-100/80 shadow-[0_-4px_12px_rgba(0,0,0,0.05)]">
      <div class="mx-auto flex w-full max-w-3xl items-center justify-between gap-3 px-3 py-3 sm:px-6">
        <button
          type="button"
          class="btn btn-ghost btn-sm sm:btn-md"
          phx-click="prev_week"
          aria-label={gettext("Prethodni tjedan")}
        >
          <.icon name="hero-chevron-left" class="size-4 sm:size-5" />
          <span class="hidden sm:inline">{gettext("Prethodni")}</span>
        </button>

        <form phx-change="select_date" class="contents">
          <button
            type="button"
            id="open-date-picker"
            phx-hook=".DatePicker"
            class="flex flex-col items-center gap-0.5 rounded-md px-3 py-1 hover:bg-base-200 focus:bg-base-200 focus:outline-none focus-visible:ring-2 focus-visible:ring-primary"
            aria-label={gettext("Odaberi tjedan")}
          >
            <span class="text-[10px] uppercase tracking-wide text-base-content/60 sm:text-xs">
              {gettext("Tjedan")}
            </span>
            <span class="text-base font-semibold sm:text-lg">
              {format_week_range(@week_days)}
            </span>
          </button>
          <input
            id="selected-date"
            type="date"
            class="absolute h-px w-px overflow-hidden opacity-0 -z-10"
            value={Date.to_iso8601(@selected_date)}
            name="date"
            aria-hidden="true"
            tabindex="-1"
          />
        </form>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".DatePicker">
          export default {
            mounted() {
              this.handler = (e) => {
                e.preventDefault()
                const input = document.getElementById("selected-date")
                if (!input) return
                if (typeof input.showPicker === "function") {
                  try { input.showPicker() } catch (_) { input.click() }
                } else {
                  input.click()
                }
              }
              this.el.addEventListener("click", this.handler)
            },
            destroyed() {
              this.el.removeEventListener("click", this.handler)
            }
          }
        </script>

        <button
          type="button"
          class="btn btn-ghost btn-sm sm:btn-md"
          phx-click="next_week"
          aria-label={gettext("Sljedeći tjedan")}
        >
          <span class="hidden sm:inline">{gettext("Sljedeći")}</span>
          <.icon name="hero-chevron-right" class="size-4 sm:size-5" />
        </button>
      </div>
    </nav>
    """
  end

  attr :uploads, :map, required: true

  defp upload_panel(assigns) do
    ~H"""
    <form
      id="workbook-upload"
      class="card w-full max-w-xl border border-base-300 bg-base-100 shadow-sm"
      phx-change="validate_upload"
      phx-submit="parse_upload"
      phx-drop-target={@uploads.workbook.ref}
    >
      <div class="card-body gap-4">
        <h2 class="card-title">{gettext("Uvoz Excel dokumenta")}</h2>
        <p class="text-sm text-base-content/70">
          {gettext("Odaberite .xlsx datoteku do veličine 5 MB.")}
        </p>

        <label class="form-control w-full">
          <span class="label-text mb-1">{gettext("Datoteka")}</span>
          <.live_file_input upload={@uploads.workbook} class="file-input file-input-bordered w-full" />
        </label>

        <%= for entry <- @uploads.workbook.entries do %>
          <div class="flex items-center justify-between gap-3 rounded-md border border-base-300 px-3 py-2">
            <span class="truncate text-sm">{entry.client_name}</span>
            <progress class="progress progress-primary w-32" value={entry.progress} max="100" />
            <button
              type="button"
              class="btn btn-ghost btn-xs"
              phx-click="cancel_entry"
              phx-value-ref={entry.ref}
              aria-label={gettext("Ukloni")}
            >
              ✕
            </button>
          </div>
          <%= for err <- upload_errors(@uploads.workbook, entry) do %>
            <p class="text-error text-sm">{upload_error_to_string(err)}</p>
          <% end %>
        <% end %>

        <%= for err <- upload_errors(@uploads.workbook) do %>
          <p class="text-error text-sm">{upload_error_to_string(err)}</p>
        <% end %>

        <div class="card-actions justify-end gap-2">
          <button type="button" class="btn btn-ghost" phx-click="toggle_import">
            {gettext("Zatvori")}
          </button>
          <button
            type="submit"
            class="btn btn-primary"
            disabled={@uploads.workbook.entries == []}
          >
            {gettext("Učitaj")}
          </button>
        </div>
      </div>
    </form>
    """
  end

  attr :text_input, :string, required: true
  attr :text_error, :any, required: true

  defp text_panel(assigns) do
    ~H"""
    <form
      id="text-import"
      class="card w-full max-w-xl border border-base-300 bg-base-100 shadow-sm"
      phx-change="validate_text"
      phx-submit="parse_text"
    >
      <div class="card-body gap-4">
        <h2 class="card-title">{gettext("Uvoz Text dokumenta")}</h2>
        <p class="text-sm text-base-content/70">
          {gettext(
            "Svaki stupac upišite u zasebnom retku u obliku 'Naziv: vrijednost'. Razdvojite slotove praznim redom."
          )}
        </p>

        <label class="form-control w-full">
          <span class="flex items-baseline justify-between gap-2">
            <span class="label-text mb-1">{gettext("Tekst")}</span>
            <button
              type="button"
              class="btn btn-ghost btn-xs"
              phx-click={JS.dispatch("click", to: "#text-file-input")}
            >
              <.icon name="hero-arrow-up-tray-mini" class="size-3.5" />
              {gettext("Učitaj iz datoteka")}
            </button>
          </span>
          <textarea
            id="text-import-input"
            name="text"
            rows="14"
            class="textarea textarea-bordered w-full font-mono text-xs"
            placeholder={
              "SlotIndex: 10101\nDate: 2026-06-01\nPlanned Start: 07.25\nProgram Code: MORN-SHOW\nProgram Name: Morning Show\nBreak #: 1\nBreak Type: Standard\nPosition: 1\nDuration (s): 15\nRate Card: Premium\nBase Price: 600\nCurrency: EUR\nStatus: Open"
            }
          >{@text_input}</textarea>
        </label>

        <input
          id="text-file-input"
          type="file"
          accept=".txt,text/plain"
          multiple
          class="hidden"
          phx-hook=".TextFileLoader"
        />
        <script :type={Phoenix.LiveView.ColocatedHook} name=".TextFileLoader">
          export default {
            mounted() {
              this.handler = async (e) => {
                const files = Array.from(e.target.files || [])
                if (files.length === 0) return
                const contents = await Promise.all(files.map((f) => f.text()))
                const textarea = document.getElementById("text-import-input")
                if (textarea) {
                  textarea.value = contents
                    .map((s) => s.replace(/\s+$/, ""))
                    .filter((s) => s.length > 0)
                    .join("\n\n")
                  textarea.dispatchEvent(new Event("input", { bubbles: true }))
                }
                e.target.value = ""
              }
              this.el.addEventListener("change", this.handler)
            },
            destroyed() {
              this.el.removeEventListener("change", this.handler)
            }
          }
        </script>

        <p :if={@text_error} class="text-error text-sm">{@text_error}</p>

        <div class="card-actions justify-end gap-2">
          <button type="button" class="btn btn-ghost" phx-click="toggle_text_import">
            {gettext("Zatvori")}
          </button>
          <button
            type="submit"
            class="btn btn-primary"
            disabled={String.trim(@text_input) == ""}
          >
            {gettext("Učitaj")}
          </button>
        </div>
      </div>
    </form>
    """
  end

  attr :samples, :list, required: true

  defp samples_panel(assigns) do
    ~H"""
    <section
      id="samples-panel"
      class="card w-full max-w-xl border border-base-300 bg-base-100 shadow-sm"
    >
      <div class="card-body gap-4">
        <div>
          <h2 class="card-title">{gettext("Uzorci")}</h2>
          <p class="text-sm text-base-content/70">
            {gettext("Povucite ili dodirnite uzorak za uvoz.")}
          </p>
        </div>

        <div
          id="sample-drop-zone"
          phx-hook=".SampleDropZone"
          class="hidden sm:flex flex-col items-center justify-center gap-2 rounded-lg border-2 border-dashed border-base-300 px-4 py-6 text-center text-sm text-base-content/60 transition-colors"
        >
          <.icon name="hero-arrow-down-on-square" class="size-6" />
          <span>{gettext("Ispustite uzorak ovdje za uvoz")}</span>
        </div>

        <%= if @samples == [] do %>
          <p class="text-center text-sm text-base-content/60 py-4">
            {gettext("Nema dostupnih uzoraka.")}
          </p>
        <% else %>
          <ul class="grid grid-cols-2 gap-3 sm:grid-cols-3 md:grid-cols-4">
            <%= for sample <- @samples do %>
              <li>
                <button
                  type="button"
                  draggable="true"
                  phx-hook=".SampleDraggable"
                  data-filename={sample.name}
                  phx-click="import_sample"
                  phx-value-name={sample.name}
                  class="flex w-full min-h-[88px] flex-col items-center justify-center gap-1 rounded-lg border border-base-300 p-3 text-center transition-colors hover:border-primary hover:bg-base-200 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary active:scale-[0.98] cursor-grab"
                  title={sample.name}
                  id={"sample-#{sample.name}"}
                >
                  <.icon
                    name={if sample.type == :workbook, do: "hero-table-cells", else: "hero-document-text"}
                    class="size-7 text-base-content/70"
                  />
                  <span class="line-clamp-2 break-all text-[11px] font-medium leading-tight sm:text-xs">
                    {sample.name}
                  </span>
                  <span class="flex items-center gap-1">
                    <span class="badge badge-ghost badge-xs">{format_bytes(sample.size)}</span>
                    <span class="badge badge-outline badge-xs">{sample.ext}</span>
                  </span>
                </button>
              </li>
            <% end %>
          </ul>
        <% end %>

        <div class="card-actions justify-end">
          <button type="button" class="btn btn-ghost" phx-click="toggle_samples">
            {gettext("Zatvori")}
          </button>
        </div>
      </div>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".SampleDraggable">
        export default {
          mounted() {
            this.onStart = (e) => {
              const name = this.el.dataset.filename
              if (!name || !e.dataTransfer) return
              e.dataTransfer.setData("text/plain", name)
              e.dataTransfer.effectAllowed = "copy"
              this.el.classList.add("opacity-50")
            }
            this.onEnd = () => this.el.classList.remove("opacity-50")
            this.el.addEventListener("dragstart", this.onStart)
            this.el.addEventListener("dragend", this.onEnd)
          },
          destroyed() {
            this.el.removeEventListener("dragstart", this.onStart)
            this.el.removeEventListener("dragend", this.onEnd)
          }
        }
      </script>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".SampleDropZone">
        export default {
          mounted() {
            this.activeClasses = ["border-primary", "bg-primary/5", "text-primary"]
            this.onOver = (e) => {
              if (!e.dataTransfer) return
              e.preventDefault()
              e.dataTransfer.dropEffect = "copy"
              this.el.classList.add(...this.activeClasses)
            }
            this.onLeave = () => this.el.classList.remove(...this.activeClasses)
            this.onDrop = (e) => {
              e.preventDefault()
              this.el.classList.remove(...this.activeClasses)
              const name = e.dataTransfer && e.dataTransfer.getData("text/plain")
              if (name) this.pushEvent("import_sample", { name })
            }
            this.el.addEventListener("dragover", this.onOver)
            this.el.addEventListener("dragleave", this.onLeave)
            this.el.addEventListener("drop", this.onDrop)
          },
          destroyed() {
            this.el.removeEventListener("dragover", this.onOver)
            this.el.removeEventListener("dragleave", this.onLeave)
            this.el.removeEventListener("drop", this.onDrop)
          }
        }
      </script>
    </section>
    """
  end

  attr :rows, :list, required: true
  attr :search, :string, required: true
  attr :sort, :any, required: true
  attr :status_filter, :any, required: true
  attr :status_options, :list, required: true
  attr :page, :integer, required: true
  attr :publishing?, :boolean, required: true

  defp preview_section(assigns) do
    filtered =
      apply_preview_view(assigns.rows, assigns.search, assigns.status_filter, assigns.sort)

    total_filtered = length(filtered)
    total_pages = max(1, ceil(total_filtered / @preview_page_size))
    page = assigns.page |> max(1) |> min(total_pages)
    page_offset = (page - 1) * @preview_page_size
    visible = Enum.slice(filtered, page_offset, @preview_page_size)

    assigns =
      assign(assigns,
        filtered_count: total_filtered,
        total_pages: total_pages,
        page: page,
        visible: visible,
        page_size: @preview_page_size
      )

    ~H"""
    <section class="card bg-base-100 border border-base-300 shadow-sm">
      <div class="card-body gap-4">
        <div class="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
          <h2 class="card-title">
            {gettext("Pregled uvoza")}
            <span class="badge badge-ghost ml-2">
              {ngettext("%{count} red", "%{count} redaka", length(@rows), count: length(@rows))}
            </span>
          </h2>
          <span class="text-sm text-base-content/70">
            {gettext("Prikazano: %{shown} od %{total}",
              shown: length(@visible),
              total: @filtered_count
            )}
          </span>
        </div>

        <form phx-change="filter_preview" class="flex flex-col gap-3 sm:flex-row sm:items-end">
          <label class="form-control w-full sm:flex-1">
            <span class="label-text mb-1">{gettext("Pretraži")}</span>
            <input
              type="search"
              name="search"
              value={@search}
              placeholder={gettext("Pretraži po programu, šifri, statusu…")}
              class="input input-bordered w-full"
            />
          </label>
          <label class="form-control w-full sm:w-56">
            <span class="label-text mb-1">{gettext("Status")}</span>
            <select name="status" class="select select-bordered w-full">
              <option value="">{gettext("Svi")}</option>
              <%= for opt <- @status_options do %>
                <option value={opt} selected={@status_filter == opt}>{opt}</option>
              <% end %>
            </select>
          </label>
        </form>

        <div class="overflow-x-auto">
          <table class="table table-zebra table-sm">
            <thead>
              <tr>
                <.preview_th field="slot_index" sort={@sort} label={gettext("Šifra slota")} />
                <.preview_th field="date" sort={@sort} label={gettext("Datum")} />
                <.preview_th field="planned_start" sort={@sort} label={gettext("Planirani početak")} />
                <.preview_th field="program_code" sort={@sort} label={gettext("Šifra programa")} />
                <.preview_th field="program_name" sort={@sort} label={gettext("Naziv programa")} />
                <.preview_th field="break_type" sort={@sort} label={gettext("Vrsta bloka")} />
                <.preview_th field="duration_seconds" sort={@sort} label={gettext("Trajanje (s)")} />
                <.preview_th field="rate_card" sort={@sort} label={gettext("Cjenik")} />
                <.preview_th field="base_price" sort={@sort} label={gettext("Cijena")} />
                <.preview_th field="currency" sort={@sort} label={gettext("Valuta")} />
                <.preview_th field="status" sort={@sort} label={gettext("Status")} />
              </tr>
            </thead>
            <tbody>
              <%= if @visible == [] do %>
                <tr>
                  <td colspan="11" class="text-center text-base-content/60 py-6">
                    {gettext("Nema rezultata.")}
                  </td>
                </tr>
              <% else %>
                <%= for row <- @visible do %>
                  <tr>
                    <td>{row.slot_index}</td>
                    <td>{row.date}</td>
                    <td>{format_time(row.planned_start)}</td>
                    <td>{row.program_code}</td>
                    <td>{row.program_name}</td>
                    <td>{row.break_type}</td>
                    <td>{row.duration_seconds}</td>
                    <td>{row.rate_card}</td>
                    <td>{format_decimal(row.base_price)}</td>
                    <td>{row.currency}</td>
                    <td>{row.status}</td>
                  </tr>
                <% end %>
              <% end %>
            </tbody>
          </table>
        </div>

        <nav
          :if={@filtered_count > @page_size}
          class="flex flex-col items-center justify-between gap-2 sm:flex-row"
        >
          <span class="text-sm text-base-content/70">
            {gettext("Stranica %{page} od %{total}", page: @page, total: @total_pages)}
          </span>
          <div class="flex items-center gap-2">
            <button
              type="button"
              class="btn btn-ghost btn-sm"
              phx-click="preview_prev_page"
              disabled={@page <= 1}
              aria-label={gettext("Prethodna stranica")}
            >
              <.icon name="hero-chevron-left" class="size-4" />
              <span class="hidden sm:inline">{gettext("Prethodna")}</span>
            </button>
            <button
              type="button"
              class="btn btn-ghost btn-sm"
              phx-click="preview_next_page"
              disabled={@page >= @total_pages}
              aria-label={gettext("Sljedeća stranica")}
            >
              <span class="hidden sm:inline">{gettext("Sljedeća")}</span>
              <.icon name="hero-chevron-right" class="size-4" />
            </button>
          </div>
        </nav>

        <div class="card-actions flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
          <button
            type="button"
            class="btn btn-ghost w-full sm:w-auto"
            phx-click="cancel_import"
            disabled={@publishing?}
          >
            {gettext("Otkaži")}
          </button>
          <button
            type="button"
            class="btn btn-primary w-full sm:w-auto"
            phx-click="publish_import"
            disabled={@publishing?}
          >
            <%= if @publishing? do %>
              <span class="loading loading-spinner loading-sm"></span>
              {gettext("Objavljujem…")}
            <% else %>
              {gettext("Objavi")}
            <% end %>
          </button>
        </div>
      </div>
    </section>
    """
  end

  attr :field, :string, required: true
  attr :sort, :any, required: true
  attr :label, :string, required: true

  defp preview_th(assigns) do
    indicator =
      case assigns.sort do
        {f, :asc} when f == assigns.field -> "▲"
        {f, :desc} when f == assigns.field -> "▼"
        _ -> ""
      end

    assigns = assign(assigns, indicator: indicator)

    ~H"""
    <th>
      <button
        type="button"
        class="flex items-center gap-1 cursor-pointer hover:text-primary"
        phx-click="sort_preview"
        phx-value-field={@field}
      >
        <span>{@label}</span>
        <span class="text-xs">{@indicator}</span>
      </button>
    </th>
    """
  end

  ## Events

  @impl true
  def handle_event("select_date", %{"date" => date_string}, socket) do
    case Date.from_iso8601(date_string) do
      {:ok, date} -> {:noreply, push_patch(socket, to: ~p"/?date=#{Date.to_iso8601(date)}")}
      _ -> {:noreply, socket}
    end
  end

  def handle_event("prev_week", _params, socket) do
    new_date = Date.add(socket.assigns.selected_date, -7)
    {:noreply, push_patch(socket, to: ~p"/?date=#{Date.to_iso8601(new_date)}")}
  end

  def handle_event("next_week", _params, socket) do
    new_date = Date.add(socket.assigns.selected_date, 7)
    {:noreply, push_patch(socket, to: ~p"/?date=#{Date.to_iso8601(new_date)}")}
  end

  def handle_event("toggle_import", _params, socket) do
    {:noreply, assign(socket, import_open?: not socket.assigns.import_open?)}
  end

  def handle_event("toggle_text_import", _params, socket) do
    {:noreply,
     assign(socket,
       text_import_open?: not socket.assigns.text_import_open?,
       text_input: "",
       text_error: nil
     )}
  end

  def handle_event("toggle_samples", _params, socket) do
    {:noreply, assign(socket, samples_open?: not socket.assigns.samples_open?)}
  end

  def handle_event("import_sample", %{"name" => name}, socket) do
    case Samples.read_and_parse(name) do
      {:ok, [_ | _] = rows} ->
        {:noreply,
         socket
         |> assign(
           preview_rows: rows,
           samples_open?: false,
           preview_search: "",
           preview_sort: nil,
           preview_status_filter: nil,
           preview_page: 1
         )
         |> put_flash(:info, gettext("Učitano %{count} redaka.", count: length(rows)))}

      {:ok, []} ->
        {:noreply, put_flash(socket, :error, gettext("Datoteka ne sadrži ispravne retke."))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, gettext("Nije moguće učitati uzorak."))}
    end
  end

  def handle_event("validate_text", %{"text" => text}, socket) do
    {:noreply, assign(socket, text_input: text, text_error: nil)}
  end

  def handle_event("parse_text", %{"text" => text}, socket) do
    case TextImporter.parse(text) do
      {:ok, [_ | _] = rows} ->
        {:noreply,
         socket
         |> assign(
           preview_rows: rows,
           text_import_open?: false,
           text_input: "",
           text_error: nil,
           preview_search: "",
           preview_sort: nil,
           preview_status_filter: nil,
           preview_page: 1
         )
         |> put_flash(:info, gettext("Učitano %{count} redaka.", count: length(rows)))}

      {:ok, []} ->
        {:noreply,
         assign(socket,
           text_input: text,
           text_error: gettext("Tekst ne sadrži ispravne retke.")
         )}

      {:error, _} ->
        {:noreply,
         assign(socket,
           text_input: text,
           text_error: gettext("Nije moguće obraditi tekst.")
         )}
    end
  end

  def handle_event("validate_upload", _params, socket), do: {:noreply, socket}

  def handle_event("cancel_entry", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :workbook, ref)}
  end

  def handle_event("parse_upload", _params, socket) do
    [parsed | _] =
      consume_uploaded_entries(socket, :workbook, fn %{path: path}, _entry ->
        {:ok, WorkbookImporter.parse(path)}
      end) ++ [{:error, :no_file}]

    case parsed do
      {:ok, rows} when rows != [] ->
        {:noreply,
         socket
         |> assign(
           preview_rows: rows,
           import_open?: false,
           preview_search: "",
           preview_sort: nil,
           preview_status_filter: nil,
           preview_page: 1
         )
         |> put_flash(:info, gettext("Učitano %{count} redaka.", count: length(rows)))}

      {:ok, []} ->
        {:noreply, put_flash(socket, :error, gettext("Datoteka ne sadrži ispravne retke."))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, gettext("Nije moguće učitati datoteku."))}
    end
  end

  def handle_event("filter_preview", params, socket) do
    {:noreply,
     assign(socket,
       preview_search: Map.get(params, "search", ""),
       preview_status_filter: blank_to_nil(Map.get(params, "status")),
       preview_page: 1
     )}
  end

  def handle_event("sort_preview", %{"field" => field}, socket) when field in @sortable_fields do
    {:noreply,
     assign(socket,
       preview_sort: cycle_sort(socket.assigns.preview_sort, field),
       preview_page: 1
     )}
  end

  def handle_event("preview_prev_page", _params, socket) do
    {:noreply, assign(socket, preview_page: max(1, socket.assigns.preview_page - 1))}
  end

  def handle_event("preview_next_page", _params, socket) do
    {:noreply, assign(socket, preview_page: socket.assigns.preview_page + 1)}
  end

  def handle_event("cancel_import", _params, socket) do
    {:noreply,
     assign(socket,
       preview_rows: [],
       preview_search: "",
       preview_sort: nil,
       preview_status_filter: nil,
       preview_page: 1
     )
     |> put_flash(:info, gettext("Uvoz otkazan."))}
  end

  def handle_event("delete_week", _params, socket) do
    require Ash.Query
    %{week_days: [first | _] = week_days} = socket.assigns
    last = List.last(week_days)

    result =
      Slot
      |> Ash.Query.filter(date >= ^first and date <= ^last)
      |> Ash.bulk_destroy(:destroy, %{}, return_errors?: true)

    case result do
      %Ash.BulkResult{status: :success} ->
        slots = slots_for_week(week_days)

        {:noreply,
         socket
         |> assign(week_buckets: bucket_slots_by_hour(slots))
         |> put_flash(:info, gettext("Slotovi u tjednu su obrisani."))}

      %Ash.BulkResult{status: status, errors: errors} ->
        require Logger
        Logger.warning("Bulk delete week #{inspect(status)}: #{inspect(errors)}")

        {:noreply,
         put_flash(socket, :error, gettext("Brisanje nije uspjelo. Pokušajte ponovno."))}
    end
  end

  def handle_event("publish_import", _params, socket) do
    %{preview_rows: rows} = socket.assigns

    socket = assign(socket, publishing?: true)

    case Ash.bulk_create(rows, Slot, :upsert,
           return_errors?: true,
           stop_on_error?: true,
           batch_size: 100
         ) do
      %Ash.BulkResult{status: :success} ->
        slots = slots_for_week(socket.assigns.week_days)

        {:noreply,
         socket
         |> assign(
           preview_rows: [],
           preview_search: "",
           preview_sort: nil,
           preview_status_filter: nil,
           publishing?: false,
           week_buckets: bucket_slots_by_hour(slots)
         )
         |> put_flash(:info, gettext("Slotovi su uspješno objavljeni."))}

      %Ash.BulkResult{status: status, errors: errors} ->
        require Logger
        Logger.warning("Bulk publish #{inspect(status)}: #{inspect(errors)}")

        {:noreply,
         socket
         |> assign(publishing?: false)
         |> put_flash(:error, gettext("Objava nije uspjela. Pokušajte ponovno."))}
    end
  end

  ## Helpers

  defp week_days(%Date{} = date) do
    start = Date.beginning_of_week(date, :monday)
    Enum.map(0..6, &Date.add(start, &1))
  end

  defp slots_for_week([first | _] = week_days) do
    require Ash.Query
    last = List.last(week_days)

    Slot
    |> Ash.Query.filter(date >= ^first and date <= ^last)
    |> Ash.Query.sort(date: :asc, planned_start: :asc)
    |> Ash.read!()
  end

  defp bucket_slots_by_hour(slots) do
    Enum.group_by(slots, &{&1.date, slot_hour(&1)})
  end

  defp slot_hour(%{planned_start: %Time{} = t}), do: t.hour
  defp slot_hour(_), do: 0

  defp slots_at(buckets, %Date{} = day, hour) when hour in 0..23 do
    Map.get(buckets, {day, hour}, [])
  end

  defp format_hour(hour) when hour in 0..23 do
    :io_lib.format("~2..0B:00", [hour]) |> IO.iodata_to_binary()
  end

  defp cycle_sort(nil, field), do: {field, :asc}
  defp cycle_sort({field, :asc}, field), do: {field, :desc}
  defp cycle_sort({field, :desc}, field), do: nil
  defp cycle_sort(_, field), do: {field, :asc}

  defp apply_preview_view(rows, search, status_filter, sort) do
    rows
    |> filter_status(status_filter)
    |> filter_search(search)
    |> sort_rows(sort)
  end

  defp filter_status(rows, nil), do: rows

  defp filter_status(rows, status), do: Enum.filter(rows, &(&1.status == status))

  defp filter_search(rows, query) when query in [nil, ""], do: rows

  defp filter_search(rows, query) do
    needle = query |> String.downcase() |> String.trim()

    Enum.filter(rows, fn row ->
      row
      |> Map.values()
      |> Enum.any?(fn value -> value && needle_in?(value, needle) end)
    end)
  end

  defp needle_in?(value, needle) do
    value
    |> to_string()
    |> String.downcase()
    |> String.contains?(needle)
  end

  defp sort_rows(rows, nil), do: rows

  defp sort_rows(rows, {field, dir}) do
    field_atom = String.to_existing_atom(field)

    Enum.sort_by(rows, fn row -> sort_key(Map.get(row, field_atom)) end, dir)
  end

  defp sort_key(nil), do: ""
  defp sort_key(%Decimal{} = d), do: Decimal.to_float(d)
  defp sort_key(%Date{} = d), do: Date.to_iso8601(d)
  defp sort_key(%Time{} = t), do: Time.to_iso8601(t)
  defp sort_key(value), do: value

  defp status_options(rows) do
    rows
    |> Enum.map(& &1.status)
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(nil), do: nil
  defp blank_to_nil(value), do: value

  defp format_time(nil), do: ""
  defp format_time(%Time{} = t), do: Calendar.strftime(t, "%H:%M")

  defp format_decimal(nil), do: ""
  defp format_decimal(%Decimal{} = d), do: Decimal.to_string(d, :normal)
  defp format_decimal(value), do: to_string(value)

  defp format_bytes(bytes) when is_integer(bytes) and bytes < 1024, do: "#{bytes} B"

  defp format_bytes(bytes) when is_integer(bytes) and bytes < 1_048_576 do
    "#{Float.round(bytes / 1024, 1)} KB"
  end

  defp format_bytes(bytes) when is_integer(bytes) do
    "#{Float.round(bytes / 1_048_576, 1)} MB"
  end

  @hr_weekdays %{
    1 => "ponedjeljak",
    2 => "utorak",
    3 => "srijeda",
    4 => "četvrtak",
    5 => "petak",
    6 => "subota",
    7 => "nedjelja"
  }

  @hr_months_genitive %{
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

  @hr_weekdays_short %{
    1 => "pon",
    2 => "uto",
    3 => "sri",
    4 => "čet",
    5 => "pet",
    6 => "sub",
    7 => "ned"
  }

  defp format_weekday(%Date{} = d), do: Map.fetch!(@hr_weekdays, Date.day_of_week(d))

  defp format_weekday_short(%Date{} = d),
    do: Map.fetch!(@hr_weekdays_short, Date.day_of_week(d))

  defp format_long_date(%Date{} = d) do
    "#{d.day}. #{Map.fetch!(@hr_months_genitive, d.month)} #{d.year}."
  end

  defp format_week_range([%Date{} = first | _] = week_days) do
    last = List.last(week_days)

    cond do
      first.year != last.year ->
        "#{format_long_date(first)} – #{format_long_date(last)}"

      first.month != last.month ->
        "#{first.day}. #{Map.fetch!(@hr_months_genitive, first.month)} – #{last.day}. #{Map.fetch!(@hr_months_genitive, last.month)} #{first.year}."

      true ->
        "#{first.day}. – #{last.day}. #{Map.fetch!(@hr_months_genitive, first.month)} #{first.year}."
    end
  end

  defp format_short_day(%Date{} = d), do: "#{d.day}.#{d.month}."

  defp slot_chip_class("Open"),
    do: "border-success/50 bg-success/15 text-success hover:bg-success/25"

  defp slot_chip_class("Booked"),
    do: "border-info/50 bg-info/15 text-info hover:bg-info/25"

  defp slot_chip_class("Reserved"),
    do: "border-warning/60 bg-warning/15 text-warning hover:bg-warning/25"

  defp slot_chip_class("Closed"),
    do: "border-error/50 bg-error/15 text-error hover:bg-error/25"

  defp slot_chip_class("Cancelled"),
    do: "border-error/50 bg-error/15 text-error hover:bg-error/25"

  defp slot_chip_class(_),
    do: "border-base-300 bg-base-200 text-base-content hover:bg-base-300"

  defp slot_tooltip(slot) do
    [
      "#{format_time(slot.planned_start)} – #{slot.program_name}",
      tooltip_field(slot.slot_index, gettext("Šifra slota")),
      tooltip_field(slot.program_code, gettext("Šifra programa")),
      tooltip_field(slot.break_type, gettext("Vrsta bloka")),
      tooltip_field(slot.status, gettext("Status")),
      tooltip_duration(slot.duration_seconds),
      tooltip_price(slot.base_price, slot.currency)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n")
  end

  defp tooltip_field(nil, _), do: nil
  defp tooltip_field("", _), do: nil
  defp tooltip_field(value, label), do: "#{label}: #{value}"

  defp tooltip_duration(nil), do: nil
  defp tooltip_duration(seconds), do: "#{gettext("Trajanje (s)")}: #{seconds}"

  defp tooltip_price(nil, _), do: nil

  defp tooltip_price(amount, currency) do
    "#{gettext("Cijena")}: #{format_decimal(amount)} #{currency || ""}"
    |> String.trim_trailing()
  end

  defp upload_error_to_string(:too_large), do: gettext("Datoteka je prevelika.")
  defp upload_error_to_string(:not_accepted), do: gettext("Vrsta datoteke nije podržana.")
  defp upload_error_to_string(:too_many_files), do: gettext("Dozvoljena je samo jedna datoteka.")
  defp upload_error_to_string(other), do: to_string(other)
end
