/// Public REST API location, shown in integration snippets.
///
/// Set it per deployment:
///
/// ```sh
/// flutter build web --dart-define=CRANETASK_API_URL=https://example.com/noggin/api/v1
/// ```
class ApiConfig {
  static const restBaseUrl = String.fromEnvironment(
    'CRANETASK_API_URL',
    defaultValue: 'https://yourdomain.com/noggin/api/v1',
  );
}
