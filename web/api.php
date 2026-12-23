<?php
declare(strict_types=1);

/**
 * Public address of the Noggin REST API on the web host.
 *
 * The API itself is the Supabase Edge Function in supabase/functions/api.
 * This file forwards each request there unchanged, so integrations keep the
 * address https://<site>/noggin/api/v1/... and this server holds no database
 * key. See docs/rest_api_guide.md for the contract.
 *
 * It passes on the method, path, query, body and the Authorization,
 * X-API-Key and Content-Type headers, and returns the status, body and the
 * Content-Type, Retry-After and X-RateLimit-* headers. The caller's IP
 * address goes along in X-Noggin-Client-IP, which the function trusts only
 * with the shared NOGGIN_PROXY_SECRET, so API key rate limits and the
 * activity log see the real address.
 */

error_reporting(0);
ini_set('display_errors', '0');

/** Long enough for a 10 MB image upload on a slow connection. */
const UPSTREAM_TIMEOUT_SECONDS = 60;
const FORWARDED_RESPONSE_HEADERS = ['content-type', 'retry-after', 'x-ratelimit-limit', 'x-ratelimit-remaining'];

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PATCH, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization, X-API-Key');
header('Access-Control-Expose-Headers: Retry-After, X-RateLimit-Limit, X-RateLimit-Remaining');
header('X-Content-Type-Options: nosniff');
header('Cache-Control: no-store');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

function fail(int $status, string $error, string $message): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(['error' => $error, 'message' => $message], JSON_UNESCAPED_SLASHES);
    exit;
}

/** Settings from the environment, else from api.config.php (git-ignored). */
function load_config(): array
{
    $file = [];
    $path = __DIR__ . '/api.config.php';
    if (is_file($path)) {
        $loaded = require $path;
        if (is_array($loaded)) {
            $file = $loaded;
        }
    }
    $pick = static function (string $name) use ($file): string {
        $env = getenv($name);
        if (is_string($env) && trim($env) !== '') {
            return trim($env);
        }
        return isset($file[$name]) ? trim((string) $file[$name]) : '';
    };

    $apiUrl = $pick('NOGGIN_API_URL');
    if ($apiUrl === '' && $pick('SUPABASE_URL') !== '') {
        $apiUrl = rtrim($pick('SUPABASE_URL'), '/') . '/functions/v1/api';
    }
    return ['api_url' => rtrim($apiUrl, '/'), 'proxy_secret' => $pick('NOGGIN_PROXY_SECRET')];
}

$config = load_config();
if ($config['api_url'] === '') {
    error_log('[noggin-api] Set NOGGIN_API_URL (or SUPABASE_URL) in api.config.php.');
    fail(503, 'ServiceUnavailable', 'The API is not configured.');
}

// /noggin/api/v1/boards?x=1 is forwarded as <api_url>/v1/boards?x=1.
$path = (string) parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
$path = preg_replace('#^/noggin#', '', $path);
$path = preg_replace('#^/api(/v1)?(?=/|$)#', '', $path);
$path = '/' . ltrim($path, '/');
$query = (string) ($_SERVER['QUERY_STRING'] ?? '');
$target = $config['api_url'] . '/v1' . $path . ($query === '' ? '' : '?' . $query);

$headers = ['X-Noggin-Client-IP: ' . ($_SERVER['REMOTE_ADDR'] ?? '')];
if ($config['proxy_secret'] !== '') {
    $headers[] = 'X-Noggin-Proxy-Secret: ' . $config['proxy_secret'];
}
$authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
if ($authorization !== '') {
    $headers[] = 'Authorization: ' . $authorization;
}
if (!empty($_SERVER['HTTP_X_API_KEY'])) {
    $headers[] = 'X-API-Key: ' . $_SERVER['HTTP_X_API_KEY'];
}

// PHP reads multipart bodies into $_FILES, so a multipart upload is sent on
// as a new multipart body; any other body is passed through as received.
if (!empty($_FILES)) {
    $body = [];
    foreach ($_FILES as $field => $file) {
        if (is_string($file['tmp_name'] ?? null) && is_uploaded_file($file['tmp_name'])) {
            $body[$field] = new CURLFile($file['tmp_name'], (string) ($file['type'] ?? ''), (string) ($file['name'] ?? 'upload'));
        }
    }
} else {
    $body = (string) file_get_contents('php://input');
    if (!empty($_SERVER['CONTENT_TYPE'])) {
        $headers[] = 'Content-Type: ' . $_SERVER['CONTENT_TYPE'];
    }
}

$responseHeaders = [];
$ch = curl_init($target);
curl_setopt_array($ch, [
    CURLOPT_CUSTOMREQUEST => $_SERVER['REQUEST_METHOD'],
    CURLOPT_HTTPHEADER => $headers,
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_TIMEOUT => UPSTREAM_TIMEOUT_SECONDS,
    CURLOPT_HEADERFUNCTION => static function ($ch, string $line) use (&$responseHeaders): int {
        $parts = explode(':', $line, 2);
        if (count($parts) === 2 && in_array(strtolower(trim($parts[0])), FORWARDED_RESPONSE_HEADERS, true)) {
            $responseHeaders[] = trim($parts[0]) . ': ' . trim($parts[1]);
        }
        return strlen($line);
    },
]);
if ($body !== '' && $body !== []) {
    curl_setopt($ch, CURLOPT_POSTFIELDS, $body);
}
$response = curl_exec($ch);
$status = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
$error = curl_error($ch);
curl_close($ch);

if ($response === false || $status === 0) {
    error_log('[noggin-api] Could not reach the API: ' . $error);
    fail(502, 'UpstreamError', 'The API is temporarily unavailable.');
}

http_response_code($status);
foreach ($responseHeaders as $line) {
    header($line);
}
echo $response;
