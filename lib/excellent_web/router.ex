defmodule ExcellentWeb.Router do
  use ExcellentWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ExcellentWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug ExcellentWeb.Plugs.RequirePassword
    plug :put_locale
  end

  defp put_locale(conn, _opts) do
    Gettext.put_locale(ExcellentWeb.Gettext, "hr")
    conn
  end

  scope "/", ExcellentWeb do
    pipe_through :browser

    live "/", HomeLive, :home
    live "/slots/:id", SlotLive, :show
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:excellent, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: ExcellentWeb.Telemetry
    end
  end
end
