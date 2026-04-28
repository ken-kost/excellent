defmodule Excellent.Accounts do
  use Ash.Domain, otp_app: :excellent, extensions: [AshAdmin.Domain]

  admin do
    show? true
  end

  resources do
    resource Excellent.Accounts.Token
    resource Excellent.Accounts.User
  end
end
