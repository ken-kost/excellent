defmodule ExcellentWeb.Plugs.RequirePassword do
  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    Plug.BasicAuth.basic_auth(conn, username: "admin", password: "hrt123")
  end
end
