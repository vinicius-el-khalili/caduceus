defmodule Caduceus.InstallationsTest do
  use Caduceus.DataCase, async: true

  import Caduceus.Fixtures

  alias Caduceus.Installations
  alias Caduceus.Devices.Device

  describe "install_device/1" do
    test "instala um dispositivo em um veículo e ativa o dispositivo" do
      org = organization_fixture()
      vehicle = vehicle_fixture(%{organization: org})
      device = device_fixture(%{organization: org})
      technician = technician_fixture()

      assert {:ok, installation} =
               Installations.install_device(%{
                 vehicle_id: vehicle.id,
                 device_id: device.id,
                 technician_id: technician.id,
                 role: :position
               })

      assert installation.role == :position
      assert installation.vehicle_id == vehicle.id
      assert Repo.get!(Device, device.id).status == :active
    end

    test "não permite dois dispositivos na mesma função do mesmo veículo" do
      org = organization_fixture()
      vehicle = vehicle_fixture(%{organization: org})
      device_a = device_fixture(%{organization: org})
      device_b = device_fixture(%{organization: org})
      technician = technician_fixture()

      assert {:ok, _installation} =
               Installations.install_device(%{
                 vehicle_id: vehicle.id,
                 device_id: device_a.id,
                 technician_id: technician.id,
                 role: :position
               })

      assert {:error, changeset} =
               Installations.install_device(%{
                 vehicle_id: vehicle.id,
                 device_id: device_b.id,
                 technician_id: technician.id,
                 role: :position
               })

      assert %{role: ["this vehicle already has a device in this role"]} = errors_on(changeset)
    end
  end
end
