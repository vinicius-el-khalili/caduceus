defmodule Caduceus.Installations.Installation do
  @moduledoc """
  An Instalação: the record of a técnico placing a dispositivo on a veículo in a given role.

  Faithful to Hermes's `OpsService`. It is the source of truth for which device holds which role on
  which vehicle. The `role` says what the device is authoritative for on that vehicle:

    * `:position`   - GPS positions
    * `:identifier` - driver identification
  """
  use Ecto.Schema
  import Ecto.Changeset

  @roles [:position, :identifier]

  def roles, do: @roles

  schema "installations" do
    field :role, Ecto.Enum, values: @roles
    field :installed_at, :utc_datetime

    belongs_to :vehicle, Caduceus.Vehicles.Vehicle
    belongs_to :device, Caduceus.Devices.Device
    belongs_to :technician, Caduceus.Technicians.Technician

    timestamps(type: :utc_datetime)
  end

  def changeset(installation, attrs) do
    installation
    |> cast(attrs, [:role, :installed_at, :vehicle_id, :device_id, :technician_id])
    |> validate_required([:role, :installed_at, :vehicle_id, :device_id, :technician_id])
    |> assoc_constraint(:vehicle)
    |> assoc_constraint(:device)
    |> assoc_constraint(:technician)
    |> unique_constraint(:role,
      name: :installations_vehicle_id_role_index,
      message: "this vehicle already has a device in this role"
    )
  end
end
