defmodule EnrouteHaye.TripsTest do
  use EnrouteHaye.DataCase

  alias EnrouteHaye.Accounts.Scope
  alias EnrouteHaye.Accounts.User
  alias EnrouteHaye.Repo
  alias EnrouteHaye.Trips
  alias EnrouteHaye.Trips.Admin, as: TripsAdmin
  alias EnrouteHaye.Trips.Trip

  import EnrouteHaye.AccountsFixtures

  test "trip owners can access their trips but other users cannot read or update them" do
    owner = user_fixture()
    other_user = user_fixture()
    owner_scope = Scope.for_user(owner)
    other_scope = Scope.for_user(other_user)
    {:ok, trip} = Trips.create_draft(owner_scope, nil, %{title: "Private trip"})

    assert %Trip{id: id} = Trips.get_trip(owner_scope, trip.id)
    assert id == trip.id
    assert Trips.get_trip(other_scope, trip.id) == nil
    assert {:error, :not_found} = Trips.update_trip(other_scope, trip.id, nil, %{title: "stolen"})
    assert Repo.get!(Trip, trip.id).title == "Private trip"
  end

  test "guest access and claiming retain token ownership semantics" do
    user = user_fixture()
    scope = Scope.for_user(user)
    guest_token = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
    other_token = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
    {:ok, trip} = Trips.create_draft(nil, guest_token, %{title: "Guest plan"})

    assert %Trip{id: id} = Trips.get_trip(nil, trip.id, guest_token)
    assert id == trip.id
    assert Trips.get_trip(nil, trip.id, other_token) == nil

    assert {:ok, claimed} = Trips.ensure_draft(scope, guest_token)
    assert claimed.user_id == user.id
    assert is_nil(claimed.guest_token_hash)
    assert Trips.get_trip(scope, trip.id)
    assert Trips.get_trip(nil, trip.id, guest_token) == nil
  end

  test "administrative trip context requires a trip-management role" do
    registered_user = user_fixture()

    trip_manager =
      user_fixture()
      |> then(fn user ->
        user |> User.role_changeset(%{role: "TRIP_MANAGER"}) |> Repo.update!()
      end)

    assert {:error, :unauthorized} =
             TripsAdmin.list_trips(Scope.for_user(registered_user), %{"page" => 1}, %{})

    assert %{entries: []} =
             TripsAdmin.list_trips(Scope.for_user(trip_manager), %{"page" => 1}, %{})
  end
end
