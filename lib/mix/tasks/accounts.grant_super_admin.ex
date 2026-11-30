defmodule Mix.Tasks.Accounts.GrantSuperAdmin do
  use Mix.Task

  @shortdoc "Assign the initial Super Admin role to a confirmed account"
  @moduledoc """
  One-time bootstrap for the first Super Admin.

  The account must already exist and have a confirmed email. The task refuses
  to run after a Super Admin has been assigned and requires typing the exact
  account email at the prompt.
  """

  alias EnrouteHaye.Accounts
  alias EnrouteHaye.Accounts.User

  @impl Mix.Task
  def run([email]) when email != "" do
    Mix.Task.run("app.start")

    confirmation =
      (Mix.shell().prompt("Type #{email} to confirm initial Super Admin assignment: ") || "")
      |> String.trim()

    if confirmation == email do
      case Accounts.bootstrap_super_admin(email) do
        {:ok, %User{email: assigned_email}} ->
          Mix.shell().info("Initial Super Admin role assigned to #{assigned_email}.")

        {:error, :already_initialized} ->
          Mix.raise("A Super Admin is already assigned; use the Super Admin role interface.")

        {:error, :not_found} ->
          Mix.raise("No confirmed account matches that email.")

        {:error, %Ecto.Changeset{}} ->
          Mix.raise("The role assignment was rejected by validation.")

        {:error, reason} ->
          Mix.raise("Could not assign the initial Super Admin role: #{inspect(reason)}")
      end
    else
      Mix.raise("Confirmation did not match; no role was changed.")
    end
  end

  def run(_args) do
    Mix.raise("Usage: mix accounts.grant_super_admin <confirmed-account-email>")
  end
end
