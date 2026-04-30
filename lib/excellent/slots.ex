defmodule Excellent.Slots do
  use Ash.Domain, otp_app: :excellent

  resources do
    resource Excellent.Slots.Slot
  end
end
