/// One request made with an API key, as recorded by the REST API.
class ApiKeyRequest {
  const ApiKeyRequest({
    required this.method,
    required this.path,
    required this.createdAt,
    this.status,
    this.ipAddress,
  });

  final String method;
  final String path;
  final DateTime createdAt;

  /// The response status, or null if the API did not record it.
  final int? status;
  final String? ipAddress;

  bool get succeeded => status != null && status! >= 200 && status! < 300;

  factory ApiKeyRequest.fromRow(Map<String, dynamic> row) {
    return ApiKeyRequest(
      method: row['method'] as String? ?? '',
      path: row['path'] as String? ?? '',
      status: (row['status'] as num?)?.toInt(),
      ipAddress: row['ip_address'] as String?,
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}
