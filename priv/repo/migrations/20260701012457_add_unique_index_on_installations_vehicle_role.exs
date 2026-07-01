defmodule Caduceus.Repo.Migrations.AddUniqueIndexOnInstallationsVehicleRole do
  use Ecto.Migration

  def change do
    create unique_index(:installations, [:vehicle_id, :role])
  end
end
