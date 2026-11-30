defmodule EnrouteHaye.Repo.Migrations.AddUserRbacRole do
  use Ecto.Migration

  def up do
    execute("""
    UPDATE users
    SET role = CASE lower(btrim(coalesce(role, '')))
      WHEN 'super_admin' THEN 'SUPER_ADMIN'
      WHEN 'administrator' THEN 'ADMINISTRATOR'
      WHEN 'admin' THEN 'ADMINISTRATOR'
      WHEN 'content_manager' THEN 'CONTENT_MANAGER'
      WHEN 'trip_manager' THEN 'TRIP_MANAGER'
      WHEN 'manager' THEN 'TRIP_MANAGER'
      WHEN 'registered_user' THEN 'REGISTERED_USER'
      WHEN 'user' THEN 'REGISTERED_USER'
      ELSE 'REGISTERED_USER'
    END
    """)

    alter table(:users) do
      modify :role, :string, null: false, default: "REGISTERED_USER"
    end

    create constraint(:users, :users_role_allowed,
             check:
               "role IN ('SUPER_ADMIN', 'ADMINISTRATOR', 'CONTENT_MANAGER', 'TRIP_MANAGER', 'REGISTERED_USER')"
           )
  end

  def down do
    drop constraint(:users, :users_role_allowed)

    alter table(:users) do
      modify :role, :string, null: true, default: nil
    end
  end
end
