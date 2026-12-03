class SshDeepLinkTarget {
  const SshDeepLinkTarget({
    required this.hostname,
    required this.port,
    this.username,
  });

  final String hostname;
  final int port;
  final String? username;
}

/// Parses `ssh://[user@]host[:port]` deep links from Android App Links and iOS URL schemes.
SshDeepLinkTarget? parseSshDeepLinkUri(Uri uri) {
  if (uri.scheme.toLowerCase() != 'ssh') {
    return null;
  }
  final host = uri.host.trim();
  if (host.isEmpty) {
    return null;
  }
  if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;
  if (uri.path.isNotEmpty && uri.path != '/') return null;
  final port = uri.hasPort ? uri.port : 22;
  final rawUser = Uri.decodeComponent(uri.userInfo).trim();
  if (rawUser.contains(':')) return null;
  final username = rawUser.isEmpty ? null : rawUser;
  return SshDeepLinkTarget(
    hostname: host,
    port: port,
    username: username?.isEmpty == true ? null : username,
  );
}
