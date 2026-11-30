defmodule EnrouteHaye.Authorization do
  @moduledoc """
  Central policy for administrative permissions and trip ownership.

  Route permissions are enforced by `EnrouteHayeWeb.UserAuth`; sensitive
  context operations should also call this module before changing data.
  """

  alias EnrouteHaye.Accounts.{Scope, User}
  alias EnrouteHaye.Trips.Trip

  @roles [
    "SUPER_ADMIN",
    "ADMINISTRATOR",
    "CONTENT_MANAGER",
    "TRIP_MANAGER",
    "REGISTERED_USER"
  ]

  @default_role "REGISTERED_USER"

  @admin_views %{
    EnrouteHayeWeb.Auth.Admin.Dashboard => :dashboard,
    EnrouteHayeWeb.Auth.Admin.Users => :users,
    EnrouteHayeWeb.Auth.Admin.Departments => :departments,
    EnrouteHayeWeb.Auth.Admin.Jobs => :jobs,
    EnrouteHayeWeb.Auth.Accommodations.Index => :accommodations,
    EnrouteHayeWeb.Auth.Review.Index => :reviews,
    EnrouteHayeWeb.Auth.Bookings.Index => :bookings,
    EnrouteHayeWeb.Auth.Events.Index => :content,
    EnrouteHayeWeb.Auth.Foods.Index => :content,
    EnrouteHayeWeb.Auth.AudioManager.Index => :content,
    EnrouteHayeWeb.Auth.Uploads.Audio => :content,
    EnrouteHayeWeb.Auth.MediaManager.Index => :content,
    EnrouteHayeWeb.Auth.Trips.Index => :trips,
    EnrouteHayeWeb.Auth.Sites.Index => :content,
    EnrouteHayeWeb.Auth.Road.Index => :transport
  }

  def roles, do: @roles
  def default_role, do: @default_role

  def valid_role?(role), do: role in @roles

  def role(%User{role: role}) when role in @roles, do: role
  def role(%Scope{user: user}), do: role(user)
  def role(_), do: nil

  def role_label(role) when role in @roles do
    role
    |> String.split("_")
    |> Enum.map_join(" ", &String.capitalize/1)
  end

  def role_label(_), do: "Unassigned"

  def can?(subject, action, resource) do
    case role(subject) do
      "SUPER_ADMIN" ->
        true

      "ADMINISTRATOR" ->
        (action == :manage and resource in [:profile, :own_trips]) or
          administrator_can?(action, resource)

      "CONTENT_MANAGER" ->
        (action == :manage and resource in [:profile, :own_trips]) or
          (action == :access and resource in [:content, :accommodations]) or
          (action == :manage and resource in [:content, :accommodations])

      "TRIP_MANAGER" ->
        (action == :manage and resource in [:profile, :own_trips]) or
          (action == :access and resource in [:trips, :bookings]) or
          (action == :manage and resource in [:trips, :bookings])

      "REGISTERED_USER" ->
        action == :manage and resource in [:profile, :own_trips]

      _ ->
        false
    end
  end

  def can_access_view?(subject, view) do
    case Map.fetch(@admin_views, view) do
      {:ok, resource} -> can?(subject, :access, resource)
      :error -> false
    end
  end

  def can_manage_roles?(subject), do: can?(subject, :assign_roles, :users)

  def owns_trip?(subject, %Trip{user_id: user_id}) when is_integer(user_id) do
    case subject_user(subject) do
      %User{id: ^user_id} -> true
      _ -> false
    end
  end

  def owns_trip?(_subject, _trip), do: false

  def can_access_trip?(subject, %Trip{} = trip) do
    can?(subject, :manage, :trips) or owns_trip?(subject, trip)
  end

  defp administrator_can?(:access, resource),
    do:
      resource in [
        :dashboard,
        :users,
        :departments,
        :jobs,
        :accommodations,
        :reviews,
        :bookings,
        :content,
        :trips,
        :transport
      ]

  defp administrator_can?(:manage, resource),
    do:
      resource in [
        :users,
        :departments,
        :jobs,
        :accommodations,
        :reviews,
        :bookings,
        :content,
        :trips,
        :transport
      ]

  defp administrator_can?(_action, _resource), do: false

  defp subject_user(%Scope{user: user}), do: user
  defp subject_user(%User{} = user), do: user
  defp subject_user(_), do: nil
end
