defmodule EnrouteHaye.AuthorizationTest do
  use EnrouteHaye.DataCase, async: true

  alias EnrouteHaye.Accounts.{Scope, User}
  alias EnrouteHaye.Authorization

  @admin_views [
    EnrouteHayeWeb.Auth.Admin.Dashboard,
    EnrouteHayeWeb.Auth.Admin.Users,
    EnrouteHayeWeb.Auth.Admin.Departments,
    EnrouteHayeWeb.Auth.Admin.Jobs,
    EnrouteHayeWeb.Auth.Accommodations.Index,
    EnrouteHayeWeb.Auth.Review.Index,
    EnrouteHayeWeb.Auth.Bookings.Index,
    EnrouteHayeWeb.Auth.Events.Index,
    EnrouteHayeWeb.Auth.Foods.Index,
    EnrouteHayeWeb.Auth.AudioManager.Index,
    EnrouteHayeWeb.Auth.Uploads.Audio,
    EnrouteHayeWeb.Auth.MediaManager.Index,
    EnrouteHayeWeb.Auth.Trips.Index,
    EnrouteHayeWeb.Auth.Sites.Index,
    EnrouteHayeWeb.Auth.Road.Index
  ]

  test "exposes only the five approved role values" do
    assert Authorization.roles() == [
             "SUPER_ADMIN",
             "ADMINISTRATOR",
             "CONTENT_MANAGER",
             "TRIP_MANAGER",
             "REGISTERED_USER"
           ]

    refute Authorization.valid_role?("admin")
  end

  test "Super Admin can access every administrative module and assign roles" do
    super_admin = %User{role: "SUPER_ADMIN"}

    assert Enum.all?(@admin_views, &Authorization.can_access_view?(super_admin, &1))
    assert Authorization.can_manage_roles?(super_admin)
  end

  test "Administrator gets operational and content permissions but not role assignment" do
    administrator = %User{role: "ADMINISTRATOR"}

    assert Authorization.can_access_view?(administrator, EnrouteHayeWeb.Auth.Admin.Users)
    assert Authorization.can_access_view?(administrator, EnrouteHayeWeb.Auth.Trips.Index)
    assert Authorization.can_access_view?(administrator, EnrouteHayeWeb.Auth.Events.Index)
    refute Authorization.can_manage_roles?(administrator)
  end

  test "Content Manager is limited to cultural content and accommodation information" do
    content_manager = %User{role: "CONTENT_MANAGER"}

    assert Authorization.can_access_view?(content_manager, EnrouteHayeWeb.Auth.Sites.Index)
    assert Authorization.can_access_view?(content_manager, EnrouteHayeWeb.Auth.Events.Index)
    refute Authorization.can_access_view?(content_manager, EnrouteHayeWeb.Auth.Admin.Dashboard)

    assert Authorization.can_access_view?(
             content_manager,
             EnrouteHayeWeb.Auth.Accommodations.Index
           )

    refute Authorization.can_access_view?(content_manager, EnrouteHayeWeb.Auth.Admin.Users)
    refute Authorization.can_access_view?(content_manager, EnrouteHayeWeb.Auth.Trips.Index)
    refute Authorization.can_manage_roles?(content_manager)
  end

  test "Trip Manager can manage trips and bookings but not users or privileged roles" do
    trip_manager = %User{role: "TRIP_MANAGER"}

    assert Authorization.can_access_view?(trip_manager, EnrouteHayeWeb.Auth.Trips.Index)
    assert Authorization.can_access_view?(trip_manager, EnrouteHayeWeb.Auth.Bookings.Index)
    refute Authorization.can_access_view?(trip_manager, EnrouteHayeWeb.Auth.Admin.Dashboard)
    refute Authorization.can_access_view?(trip_manager, EnrouteHayeWeb.Auth.Admin.Users)
    refute Authorization.can_manage_roles?(trip_manager)
  end

  test "Registered User has no administrative access and can manage own resources" do
    registered_user = %User{role: "REGISTERED_USER"}

    refute Enum.any?(@admin_views, &Authorization.can_access_view?(registered_user, &1))
    assert Authorization.can?(registered_user, :manage, :profile)
    assert Authorization.can?(Scope.for_user(registered_user), :manage, :own_trips)
  end

  test "unknown LiveViews and invalid roles are denied" do
    assert not Authorization.can_access_view?(
             %User{role: "UNKNOWN"},
             EnrouteHayeWeb.Auth.Trips.Index
           )

    refute Authorization.can_access_view?(%User{role: "SUPER_ADMIN"}, String)
    refute Authorization.can?(:manage, :trips, nil)
  end
end
