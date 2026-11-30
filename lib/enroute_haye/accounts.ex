defmodule EnrouteHaye.Accounts do
  @moduledoc """
  The Accounts context.
  """

  import Ecto.Query, warn: false
  alias EnrouteHaye.Repo

  alias EnrouteHaye.Accounts.{Scope, User, UserToken, UserNotifier}
  alias EnrouteHaye.Authorization

  def list_users(table_params \\ %{}, filters \\ %{}) do
    page = EnrouteHayeWeb.Pagination.param_value(table_params, "page", 1)
    page_size = EnrouteHayeWeb.Pagination.param_value(table_params, "page_size", 10)
    order_by = table_params["order_by"] || %{"sort_field" => "id", "sort_direction" => "desc"}
    search = get_in(table_params, ["filter", "isearch"]) || ""
    status = filters[:status_filter] || filters["status_filter"] || ""

    User
    |> apply_search(search)
    |> apply_status(status)
    |> apply_order(order_by)
    |> Repo.paginate(page: page, page_size: page_size)
  end

  ## ======================
  ## DATABASE GETTERS
  ## ======================

  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: email)
  end

  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = Repo.get_by(User, email: email)
    if User.valid_password?(user, password), do: user
  end

  def get_user!(id), do: Repo.get!(User, id)
  def get_user(id), do: Repo.get(User, id)

  def change_user(%User{} = user, attrs \\ %{}), do: User.admin_changeset(user, attrs)

  def create_user(attrs) do
    %User{}
    |> User.admin_changeset(attrs)
    |> Repo.insert()
  end

  def update_user(%User{} = user, attrs) do
    user
    |> User.admin_changeset(attrs)
    |> Repo.update()
  end

  def assign_role(%Scope{user: %User{} = actor}, user_id, role) do
    with true <- Authorization.can_manage_roles?(actor),
         {:ok, id} <- parse_user_id(user_id),
         false <- id == actor.id,
         %User{} = user <- Repo.get(User, id) do
      user
      |> User.role_changeset(%{role: role})
      |> Repo.update()
    else
      false -> {:error, :unauthorized}
      nil -> {:error, :not_found}
      {:error, _} = error -> error
    end
  end

  def assign_role(_scope, _user_id, _role), do: {:error, :unauthorized}

  def bootstrap_super_admin(email) when is_binary(email) do
    Repo.transact(fn ->
      users = Repo.all(from user in User, lock: "FOR UPDATE")

      cond do
        Enum.any?(users, &(&1.role == "SUPER_ADMIN")) ->
          {:error, :already_initialized}

        user =
            Enum.find(users, fn user ->
              user.confirmed_at &&
                  String.downcase(user.email) == String.downcase(String.trim(email))
            end) ->
          user
          |> User.role_changeset(%{role: "SUPER_ADMIN"})
          |> Repo.update()

        true ->
          {:error, :not_found}
      end
    end)
  end

  def get_user_by_magic_link_token(token) do
    with {:ok, query} <- UserToken.verify_magic_link_token_query(token),
         {user, _token} <- Repo.one(query) do
      user
    else
      _ -> nil
    end
  end

  def login_user_by_magic_link(token) do
    {:ok, query} = UserToken.verify_magic_link_token_query(token)

    case Repo.one(query) do
      {%User{confirmed_at: nil, hashed_password: hash}, _token} when not is_nil(hash) ->
        raise "magic link log in is not allowed for unconfirmed users with a password set!"

      {%User{confirmed_at: nil} = user, _token} ->
        user |> User.confirm_changeset() |> update_user_and_delete_all_tokens()

      {user, token} ->
        Repo.delete!(token)
        {:ok, {user, []}}

      nil ->
        {:error, :not_found}
    end
  end

  def deliver_login_instructions(%User{} = user, magic_link_url_fun)
      when is_function(magic_link_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "login")
    Repo.insert!(user_token)
    UserNotifier.deliver_login_instructions(user, magic_link_url_fun.(encoded_token))
  end

  def sudo_mode?(user, minutes \\ -20)

  def sudo_mode?(%User{authenticated_at: %DateTime{} = authenticated_at}, minutes) do
    DateTime.after?(authenticated_at, DateTime.add(DateTime.utc_now(), minutes, :minute))
  end

  def sudo_mode?(_user, _minutes), do: false

  ## ======================
  ## REGISTRATION
  ## ======================
  #  EnrouteHaye.Accounts.register_user(

  #    user = %{
  #       email: "dev@dev.com",
  #       password: "dev@dev.com",
  #        job_id: 1
  #    }
  # )

  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  def change_user_registration(user, attrs \\ %{}) do
    User.registration_changeset(user, attrs)
  end

  ## ======================
  ## EMAIL (OPTIONAL KEEP)
  ## ======================

  def change_user_email(user, attrs \\ %{}, opts \\ []) do
    User.email_changeset(user, attrs, opts)
  end

  def update_user_email(user, token) do
    context = "change:#{user.email}"

    Repo.transact(fn ->
      with {:ok, query} <- UserToken.verify_change_email_token_query(token, context),
           %UserToken{sent_to: email} <- Repo.one(query),
           {:ok, user} <- Repo.update(User.email_changeset(user, %{email: email})),
           {_count, _} <-
             Repo.delete_all(from(UserToken, where: [user_id: ^user.id, context: ^context])) do
        {:ok, user}
      else
        _ -> {:error, :transaction_aborted}
      end
    end)
  end

  ## ======================
  ## PASSWORD
  ## ======================

  def change_user_password(user, attrs \\ %{}, opts \\ []) do
    User.password_changeset(user, attrs, opts)
  end

  def update_user_password(user, attrs) do
    user
    |> User.password_changeset(attrs)
    |> update_user_and_delete_all_tokens()
  end

  ## ======================
  ## SESSION
  ## ======================

  def generate_user_session_token(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  def delete_user_session_token(token) do
    Repo.delete_all(from(UserToken, where: [token: ^token, context: "session"]))
    :ok
  end

  ## ======================
  ## EMAIL NOTIFICATIONS (OPTIONAL)
  ## ======================

  def deliver_user_update_email_instructions(%User{} = user, current_email, update_email_url_fun)
      when is_function(update_email_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "change:#{current_email}")

    Repo.insert!(user_token)

    UserNotifier.deliver_update_email_instructions(
      user,
      update_email_url_fun.(encoded_token)
    )
  end

  ## ======================
  ## INTERNAL HELPERS
  ## ======================

  defp update_user_and_delete_all_tokens(changeset) do
    Repo.transact(fn ->
      with {:ok, user} <- Repo.update(changeset) do
        tokens = Repo.all_by(UserToken, user_id: user.id)

        Repo.delete_all(from(t in UserToken, where: t.id in ^Enum.map(tokens, & &1.id)))

        {:ok, {user, tokens}}
      end
    end)
  end

  # ── Private query helpers ────────────────────────────────────────────

  defp apply_search(query, ""), do: query

  defp apply_search(query, search) do
    term = "%#{search}%"
    where(query, [f], ilike(f.name, ^term) or ilike(f.description, ^term))
  end

  defp apply_status(query, ""), do: query

  defp apply_status(query, status) do
    where(query, [f], f.status == ^status)
  end

  defp apply_order(query, %{"sort_field" => field, "sort_direction" => direction}) do
    order = if direction == "asc", do: :asc, else: :desc

    case field do
      "name" -> order_by(query, [f], [{^order, f.name}])
      "status" -> order_by(query, [f], [{^order, f.status}])
      "inserted_at" -> order_by(query, [f], [{^order, f.inserted_at}])
      _ -> order_by(query, [f], [{^order, f.id}])
    end
  end

  defp apply_order(query, _), do: order_by(query, [f], desc: f.id)

  defp parse_user_id(id) when is_integer(id) and id > 0, do: {:ok, id}

  defp parse_user_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {value, ""} when value > 0 -> {:ok, value}
      _ -> {:error, :invalid_id}
    end
  end

  defp parse_user_id(_), do: {:error, :invalid_id}
end
