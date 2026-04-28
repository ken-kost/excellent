defmodule Excellent.Repo do
  use Ecto.Repo,
    otp_app: :excellent,
    adapter: Ecto.Adapters.Postgres
end
