defmodule EnrouteHayeWeb.Auth.Admin.Users do
  use EnrouteHayeWeb, :live_view

  alias EnrouteHayeWeb.Pagination
  alias EnrouteHaye.Accounts.User
  alias EnrouteHaye.Accounts
  alias EnrouteHaye.Authorization
  alias EnrouteHayeWeb.Datatable.Table

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:page_title, "Users")
      |> assign(:data_loader, false)
      |> assign(:data, [])
      |> assign(:data_pagenations, [])
      |> assign(filter_expanded: false)
      |> assign(:status_filter, "")
      |> assign(:search_filter, "")
      |> assign(:user, %User{})
      |> Pagination.order_by_composer()
      |> Pagination.i_search_composer()

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {:noreply,
     socket
     |> assign(params: %{})
     |> apply_action(socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    socket
    |> assign(:page_title, "Edit User")
    |> assign(:user, Accounts.get_user!(id))
  end

  defp apply_action(socket, :new, _params) do
    socket
    |> assign(:page_title, "New User")
    |> assign(:user, %User{})
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:page_title, "Users")
    |> assign(:user, nil)
    |> fetch_filtered_users()
  end

  @impl true
  def handle_info(
        {EnrouteHayeWeb.Users.FormComponent, {:saved, _user}},
        socket
      ) do
    {:noreply, fetch_filtered_users(socket)}
  end

  @impl true
  def handle_event("add_user", _params, socket) do
    {:noreply,
     socket
     |> assign(:page_title, "New User")
     |> assign(:user, %User{})
     |> assign(:live_action, :new)}
  end

  def handle_event("edit", %{"id" => id}, socket) do
    {:noreply,
     socket
     |> assign(:page_title, "Edit User")
     |> assign(:user, Accounts.get_user!(id))
     |> assign(:live_action, :edit)}
  end

  def handle_event(
        "assign_role",
        %{"role_assignment" => %{"user_id" => id, "role" => role}},
        socket
      ) do
    case Accounts.assign_role(socket.assigns.current_scope, id, role) do
      {:ok, _user} ->
        {:noreply,
         socket
         |> fetch_filtered_users()
         |> put_flash(:info, "User role updated.")}

      {:error, :unauthorized} ->
        {:noreply, put_flash(socket, :error, "You are not authorized to assign roles.")}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "User not found.")}

      {:error, :invalid_id} ->
        {:noreply, put_flash(socket, :error, "Invalid user ID.")}

      {:error, %Ecto.Changeset{}} ->
        {:noreply, put_flash(socket, :error, "Role was not changed.")}
    end
  end

  @impl true
  def handle_event("close", _params, socket) do
    {:noreply, assign(socket, :live_action, :index)}
  end

  @impl true
  def handle_event("toggle-filter", _, socket) do
    {:noreply, assign(socket, filter_expanded: !socket.assigns.filter_expanded)}
  end

  @impl true
  def handle_event("filter", %{"filter" => filters} = _params, socket) do
    {:noreply,
     socket
     |> assign(:status_filter, filters["status_filter"])
     |> assign(:search_filter, filters["search_filter"])
     |> fetch_filtered_users()}
  end

  defp fetch_filtered_users(socket) do
    filters = %{
      search_filter: socket.assigns.search_filter,
      status_filter: socket.assigns.status_filter
    }

    data =
      Accounts.list_users(
        Pagination.create_table_params(socket, socket.assigns.params),
        filters
      )

    socket
    |> assign(:data, data.entries)
    |> assign(:data_pagenations, Map.drop(data, [:entries]))
    |> assign(data_loader: false)
  end

  # ── Render ───────────────────────────────────────────────────────────

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin_app flash={@flash} current_scope={@current_scope} current_page={:users}>
      <div style="padding: 1.5rem; display: flex; flex-direction: column; gap: 1.5rem;">
        <%!-- ══ PAGE HEADER ══ --%>
        <div style="display: flex; align-items: center; justify-content: space-between;">
          <div>
            <h1 style="font-size: 1.1rem; font-weight: 700; color: #1a1a1a; margin-bottom: 0.2rem;">
              User Management
            </h1>

            <p style="font-size: 0.82rem; color: #9ca3af;">Manage user listings and their details.</p>
          </div>

          <div style="display: flex; align-items: center; gap: 0.75rem;">
            <%!-- Filter toggle --%>
            <button
              phx-click="toggle-filter"
              style="display: inline-flex; align-items: center; gap: 0.4rem;
                     padding: 0.45rem 1rem; font-size: 0.82rem; font-weight: 500;
                     color: #374151; background: #fff; border: 1px solid #E8E2D9;
                     border-radius: 0.5rem; cursor: pointer; transition: background 0.15s;"
              onmouseover="this.style.background='#FAF8F5'"
              onmouseout="this.style.background='#fff'"
            >
              <.icon name="hero-funnel" class="size-4" /> Filter
            </button>
            <%!-- New user --%>
            <button
              phx-click="add_user"
              style="display: inline-flex; align-items: center; gap: 0.4rem;
                     padding: 0.45rem 1rem; font-size: 0.82rem; font-weight: 500;
                     color: #fff; background: #8B1A1A; border: none;
                     border-radius: 0.5rem; cursor: pointer; transition: opacity 0.15s;"
              onmouseover="this.style.opacity='0.88'"
              onmouseout="this.style.opacity='1'"
            >
              <.icon name="hero-plus" class="size-4" /> New User
            </button>
          </div>
        </div>
        <%!-- ══ FILTER PANEL ══ --%>
        <%= if @filter_expanded do %>
          <div style="background: #fff; border: 1px solid #E8E2D9;
                      border-top: 3px solid #8B1A1A; border-radius: 0.75rem; padding: 1.25rem;">
            <p style="font-size: 0.75rem; font-weight: 600; color: #374151;
                      text-transform: uppercase; letter-spacing: 0.08em; margin-bottom: 1rem;">
              Filters
            </p>

            <.form for={%{}} as={:filter} phx-change="filter">
              <div style="display: grid; grid-template-columns: repeat(3, 1fr); gap: 1rem;">
                <div style="display: flex; flex-direction: column; gap: 0.35rem;">
                  <label style="font-size: 0.75rem; font-weight: 500; color: #374151;">Search</label>
                  <.input
                    name="filter[search_filter]"
                    placeholder="Search users..."
                    value={@search_filter}
                  />
                </div>

                <div style="display: flex; flex-direction: column; gap: 0.35rem;">
                  <label style="font-size: 0.75rem; font-weight: 500; color: #374151;">Status</label>
                  <.input
                    type="select"
                    name="filter[status_filter]"
                    prompt="All"
                    options={[{"Active", "active"}, {"Inactive", "inactive"}]}
                    value={@status_filter}
                  />
                </div>
              </div>
            </.form>
          </div>
        <% end %>
        <%!-- ══ TABLE CARD ══ --%>
        <div style="background: #fff; border: 1px solid #E8E2D9; border-radius: 0.75rem; overflow: hidden;">
          <div style="padding: 1rem 1.25rem; border-bottom: 1px solid #E8E2D9;">
            <h2 style="font-size: 0.85rem; font-weight: 600; color: #374151;">All Users</h2>
          </div>

          <Table.table id="tbl_users" rows={@data}>
            <:col :let={user} label="Name">
              <span style="color: #374151; font-weight: 500;">{user.name}</span>
            </:col>

            <:col :let={user} label="Email"><span style="color: #6b7280;">{user.email}</span></:col>

            <:col :let={user} label="Role">
              <span style="color: #6b7280;">{Authorization.role_label(user.role)}</span>
              <.form
                :if={
                  Authorization.can_manage_roles?(@current_scope) and
                    user.id != @current_scope.user.id
                }
                for={%{}}
                as={:role_assignment}
                phx-change="assign_role"
                style="display: inline-block; margin-left: 0.5rem;"
              >
                <.input type="hidden" name="role_assignment[user_id]" value={user.id} />
                <.input
                  type="select"
                  name="role_assignment[role]"
                  value={user.role}
                  options={Enum.map(Authorization.roles(), &{Authorization.role_label(&1), &1})}
                  aria-label={"Change role for #{user.email}"}
                />
              </.form>
            </:col>

            <:action :let={user}>
              <button
                phx-click="edit"
                phx-value-id={user.id}
                style="display: inline-flex; align-items: center; gap: 0.3rem;
                       padding: 0.25rem 0.65rem; font-size: 0.75rem; font-weight: 500;
                       color: #8B1A1A; background: rgba(139,26,26,0.08);
                       border: none; border-radius: 0.4rem; cursor: pointer; transition: background 0.15s;"
                onmouseover="this.style.background='rgba(139,26,26,0.15)'"
                onmouseout="this.style.background='rgba(139,26,26,0.08)'"
              >
                <.icon name="hero-pencil-square" class="size-3" /> Edit
              </button>
            </:action>
          </Table.table>
          <%!-- Loading spinner --%>
          <%= if @data_loader do %>
            <div style="padding: 2.5rem; text-align: center;">
              <svg
                xmlns="http://www.w3.org/2000/svg"
                style="width: 2rem; height: 2rem; color: #8B1A1A; animation: spin 1s linear infinite; margin: 0 auto;"
                fill="none"
                viewBox="0 0 24 24"
              >
                <circle
                  style="opacity: 0.25;"
                  cx="12"
                  cy="12"
                  r="10"
                  stroke="currentColor"
                  stroke-width="4"
                />
                <path
                  style="opacity: 0.75;"
                  fill="currentColor"
                  d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962
                         7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"
                />
              </svg>
            </div>
          <% end %>
          <%!-- Pagination --%>
          <div style="border-top: 1px solid #E8E2D9;">
            <.live_component
              module={EnrouteHayeWeb.PaginationComponent}
              id="PaginationComponent"
              params={@params}
              pagination_data={@data_pagenations}
            />
          </div>
        </div>
        <%!-- ══ MODAL ══ --%>
        <%= if @live_action in [:new, :edit] do %>
          <.modal
            id={"crud-user-modal-#{(@user && @user.id) || :new}"}
            show
            on_cancel={JS.push("close")}
          >
            <.live_component
              module={EnrouteHayeWeb.Users.FormComponent}
              id={(@user && @user.id) || :new}
              title={@page_title}
              action={@live_action}
              user={@user}
              patch={~p"/admin/users"}
            />
          </.modal>
        <% end %>
      </div>
    </Layouts.admin_app>
    """
  end
end
