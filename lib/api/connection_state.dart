/// Trạng thái socket. Chỉ connected sau khi nhận AUTHENTICATED.
enum ServerConnectionState {
  disconnected,
  connecting,
  authenticating,
  connected,
  reconnecting,
  failed,
}
