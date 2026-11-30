defmodule EnrouteHayeWeb.AdminRBACTest do
  use EnrouteHayeWeb.ConnCase

  import Phoenix.LiveViewTest
  import EnrouteHaye.AccountsFixtures

  alias EnrouteHaye.Accounts
  alias EnrouteHaye.Accounts.User
  alias EnrouteHaye.Repo
  alias EnrouteHaye.Schema.Audio

  test "Registered Users cannot open administrative LiveViews", %{conn: conn} do
    user = user_fixture()
    conn = log_in_user(conn, user)

    assert {:error, {:redirect, %{to: "/"}}} = live(conn, "/admin/users")
    assert {:ok, _view, _html} = live(conn, "/audio")
  end

  test "Registered Users can play audio but cannot save tracks", %{conn: conn} do
    user = user_fixture()
    conn = log_in_user(conn, user)
    existing_tracks = Repo.aggregate(Audio, :count, :id)
    assert {:ok, view, _html} = live(conn, "/audio")

    render_click(view, "save", %{"title" => "Unauthorized track", "artist" => "Attacker"})

    assert Repo.aggregate(Audio, :count, :id) == existing_tracks
  end

  test "Content Manager can open content administration but not user administration", %{
    conn: conn
  } do
    user = user_with_role("CONTENT_MANAGER")
    conn = log_in_user(conn, user)

    assert {:ok, _view, html} = live(conn, "/admin/events")
    assert {:ok, _view, _html} = live(conn, "/audio")
    refute html =~ ~s(href="/admin/users")
    assert {:error, {:redirect, %{to: "/"}}} = live(conn, "/admin/users")
  end

  test "Trip Manager can open trip administration but not user administration", %{conn: conn} do
    user = user_with_role("TRIP_MANAGER")
    conn = log_in_user(conn, user)

    assert {:ok, _view, _html} = live(conn, "/admin/trips")
    assert {:error, {:redirect, %{to: "/"}}} = live(conn, "/admin/users")
  end

  test "Administrator cannot assign a privileged role through a crafted role update", %{
    conn: conn
  } do
    administrator = user_with_role("ADMINISTRATOR")
    target = user_fixture()
    scope = EnrouteHaye.Accounts.Scope.for_user(administrator)
    conn = log_in_user(conn, administrator)

    assert {:ok, view, html} = live(conn, "/admin/users")
    refute html =~ "Change role for"

    assert render_change(view, "assign_role", %{
             "role_assignment" => %{
               "user_id" => to_string(target.id),
               "role" => "SUPER_ADMIN"
             }
           }) =~ "not authorized"

    assert {:error, :unauthorized} = Accounts.assign_role(scope, target.id, "SUPER_ADMIN")
    assert Repo.get!(User, target.id).role == "REGISTERED_USER"
  end

  test "Super Admin sees role assignment controls and may assign a role to another user", %{
    conn: conn
  } do
    super_admin = user_with_role("SUPER_ADMIN")
    target = user_fixture()
    conn = log_in_user(conn, super_admin)

    assert {:ok, view, html} = live(conn, "/admin/users")
    assert html =~ "Change role for"

    assert render_change(view, "assign_role", %{
             "role_assignment" => %{
               "user_id" => to_string(target.id),
               "role" => "CONTENT_MANAGER"
             }
           }) =~ "User role updated"

    assert Repo.get!(User, target.id).role == "CONTENT_MANAGER"
  end

  test "an active LiveView rechecks authorization after a user's role is downgraded", %{
    conn: conn
  } do
    administrator = user_with_role("ADMINISTRATOR")
    conn = log_in_user(conn, administrator)
    assert {:ok, view, _html} = live(conn, "/admin/users")

    administrator
    |> User.role_changeset(%{role: "REGISTERED_USER"})
    |> Repo.update!()

    render_click(view, "toggle-filter")
    assert_redirect(view, "/")
  end

  defp user_with_role(role) do
    user = user_fixture()
    user |> User.role_changeset(%{role: role}) |> Repo.update!()
  end
end
