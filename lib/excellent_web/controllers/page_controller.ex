defmodule ExcellentWeb.PageController do
  use ExcellentWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
