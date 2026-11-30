defmodule EnrouteHayeWeb.Auth.Audio.Index do
  use EnrouteHayeWeb, :live_view

  alias EnrouteHaye.Accounts
  alias EnrouteHaye.Accounts.{Scope, User}
  alias EnrouteHaye.Authorization
  alias EnrouteHaye.Context.CxtAudio

  def mount(_params, _session, socket) do
    tracks = CxtAudio.list_audios(%{"page_size" => 100}).entries

    socket =
      maybe_allow_audio_upload(socket)
      |> assign(:tracks, tracks)
      # ← pick first track
      |> assign(:current_track, List.first(tracks))

    {:ok, socket}
  end

  def handle_event("play", %{"url" => url}, socket) do
    {:noreply, push_event(socket, "play_track", %{url: url})}
  end

  def handle_event("save", params, socket) do
    if can_manage_content_now?(socket.assigns.current_scope) do
      save_audio(params, socket)
    else
      {:noreply, put_flash(socket, :error, "You are not authorized to manage cultural content.")}
    end
  end

  defp save_audio(params, socket) do
    uploaded_files =
      consume_uploaded_entries(socket, :audio, fn %{path: path}, entry ->
        dest =
          Path.join([
            :code.priv_dir(:enroute_haye),
            "static/uploads/audio",
            entry.client_name
          ])

        File.cp!(path, dest)
        {:ok, "/uploads/audio/#{entry.client_name}"}
      end)

    file_url = List.first(uploaded_files)

    CxtAudio.create_audio(%{
      title: params["title"],
      artist: params["artist"],
      file_url: file_url,
      duration: 0
    })

    tracks = CxtAudio.list_audios(%{"page_size" => 100}).entries

    socket =
      socket
      |> assign(:tracks, tracks)
      |> assign(:current_track, List.first(tracks))

    {:noreply, socket}
  end

  defp maybe_allow_audio_upload(socket) do
    if Authorization.can?(socket.assigns.current_scope, :manage, :content) do
      allow_upload(socket, :audio,
        accept: ~w(.mp3 .wav),
        max_entries: 1,
        max_file_size: 20_000_000
      )
    else
      socket
    end
  end

  defp can_manage_content_now?(%Scope{user: %User{id: id}}) when not is_nil(id) do
    case Accounts.get_user(id) do
      %User{} = user -> Authorization.can?(user, :manage, :content)
      _ -> false
    end
  end

  defp can_manage_content_now?(_scope), do: false
end
