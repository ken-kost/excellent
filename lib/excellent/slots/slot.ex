defmodule Excellent.Slots.Slot do
  use Ash.Resource,
    otp_app: :excellent,
    domain: Excellent.Slots,
    data_layer: Ash.DataLayer.Ets

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    create :upsert do
      accept [
        :slot_index,
        :date,
        :planned_start,
        :program_code,
        :program_name,
        :break_number,
        :break_type,
        :position,
        :duration_seconds,
        :rate_card,
        :base_price,
        :currency,
        :status
      ]

      upsert? true
      upsert_identity :date_and_slot_index

      upsert_fields [
        :planned_start,
        :program_code,
        :program_name,
        :break_number,
        :break_type,
        :position,
        :duration_seconds,
        :rate_card,
        :base_price,
        :currency,
        :status
      ]
    end

    update :close do
      accept []
      require_atomic? false
      change set_attribute(:status, "Closed")
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :slot_index, :string, public?: true
    attribute :date, :date, public?: true, allow_nil?: false
    attribute :planned_start, :time, public?: true
    attribute :program_code, :string, public?: true
    attribute :program_name, :string, public?: true
    attribute :break_number, :string, public?: true
    attribute :break_type, :string, public?: true
    attribute :position, :string, public?: true
    attribute :duration_seconds, :integer, public?: true
    attribute :rate_card, :string, public?: true
    attribute :base_price, :decimal, public?: true
    attribute :currency, :string, public?: true, default: "EUR"
    attribute :status, :string, public?: true

    create_timestamp :inserted_at
    update_timestamp :updated_at
  end

  identities do
    identity :date_and_slot_index, [:date, :slot_index], pre_check_with: Excellent.Slots
  end
end
