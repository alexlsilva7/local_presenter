const int audienceProtocolVersion = 1;

/// Missing version denotes the legacy, unversioned protocol.
void validateAudienceProtocolVersion(Map<String, dynamic> message) {
  final version = message['protocolVersion'];
  if (version != null &&
      (version is! int || version != audienceProtocolVersion)) {
    throw const FormatException('Versão de protocolo não suportada.');
  }
}
