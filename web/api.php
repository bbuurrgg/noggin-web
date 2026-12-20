<?php
declare(strict_types=1);

/**
 * Noggin REST API for Apache / PHP hosting.
 *
 * Lets external websites, bug forms and plugins create and manage board items.
 * See docs/rest_api_guide.md for the public contract.
 *
 * Security model
 * --------------
 * - Requests authenticate with a Noggin API key (`ngn_...`) or a Supabase user
 *   access token (JWT).
 * - Data access uses the Supabase service-role key, so EVERY board-level
 *   operation is authorised here with require_board_access(), which combines
 *   the key's board/scope restrictions with the user's real board role
 *   (public.api_board_role, supabase/migrations/20261217000000_lock_down_api_access.sql).
 * - The service-role key is read from the environment or from api.config.php
 *   (never committed; see api.config.example.php). Without it the API refuses
 *   to serve requests instead of silently falling back to weaker access.
 */

error_reporting(0);
ini_set('display_errors', '0');

const API_VERSION = '2.0.0';
const MAX_UPLOAD_BYTES = 10 * 1024 * 1024;
/** Signed attachment links are valid for one hour. */
const ATTACHMENT_LINK_SECONDS = 3600;
const MAX_TITLE_LENGTH = 160;
const ALLOWED_ITEM_TYPES = ['task', 'story', 'epic', 'bug'];
const ALLOWED_PRIORITIES = ['low', 'medium', 'high', 'urgent'];
const ALLOWED_IMAGE_TYPES = [
    'image/png' => 'png',
    'image/jpeg' => 'jpg',
    'image/gif' => 'gif',
    'image/webp' => 'webp',
];
const UUID_PATTERN = '/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i';

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PATCH, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization, X-API-Key');
header('Access-Control-Expose-Headers: Retry-After, X-RateLimit-Limit, X-RateLimit-Remaining');
header('Content-Type: application/json; charset=utf-8');
header('X-Content-Type-Options: nosniff');
header('Cache-Control: no-store');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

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

    return [
        'url' => rtrim($pick('SUPABASE_URL'), '/'),
        'service_key' => $pick('SUPABASE_SERVICE_ROLE_KEY'),
    ];
}

$CONFIG = load_config();

// ---------------------------------------------------------------------------
// Responses
// ---------------------------------------------------------------------------

/** Id of this request in the API key activity log, once authenticated. */
$GLOBALS['api_request_id'] = null;

function respond(int $status, array $body): void
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_SLASHES);
    $requestId = $GLOBALS['api_request_id'];
    if ($requestId !== null) {
        $GLOBALS['api_request_id'] = null;
        // Send the response first; recording its status can wait.
        if (function_exists('fastcgi_finish_request')) {
            fastcgi_finish_request();
        }
        supabase_request('/rest/v1/rpc/api_key_finish_request', 'POST', [
            'target_request_id' => $requestId,
            'response_status' => $status,
        ]);
    }
    exit;
}

function fail(int $status, string $error, string $message): void
{
    respond($status, ['error' => $error, 'message' => $message]);
}

// ---------------------------------------------------------------------------
// Supabase client
// ---------------------------------------------------------------------------

/**
 * @param string|array|null $body
 * @return array{status:int,data:mixed}
 */
function supabase_request(string $path, string $method = 'GET', $body = null, array $extraHeaders = []): array
{
    global $CONFIG;

    // Defaults keyed by lower-case header name; $extraHeaders override them.
    $headers = [
        'apikey' => 'apikey: ' . $CONFIG['service_key'],
        'authorization' => 'Authorization: Bearer ' . $CONFIG['service_key'],
        'prefer' => 'Prefer: return=representation',
        'content-type' => 'Content-Type: application/json',
    ];
    foreach ($extraHeaders as $header) {
        $headers[strtolower(trim(strstr($header, ':', true)))] = $header;
    }

    $ch = curl_init($CONFIG['url'] . '/' . ltrim($path, '/'));
    curl_setopt_array($ch, [
        CURLOPT_CUSTOMREQUEST => $method,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_HTTPHEADER => array_values($headers),
        CURLOPT_SSL_VERIFYPEER => true,
        CURLOPT_SSL_VERIFYHOST => 2,
        CURLOPT_TIMEOUT => 30,
        CURLOPT_CONNECTTIMEOUT => 10,
    ]);
    if ($body !== null) {
        curl_setopt($ch, CURLOPT_POSTFIELDS, is_string($body) ? $body : json_encode($body));
    }

    $response = curl_exec($ch);
    $status = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $errno = curl_errno($ch);
    curl_close($ch);

    if ($errno !== 0) {
        error_log("[noggin-api] upstream network error $errno on $method $path");
        return ['status' => 502, 'data' => null];
    }

    // A JSON null (e.g. a function that found nothing) must stay null: falling
    // back to the raw text would turn it into the string "null".
    $decoded = json_decode((string) $response, true);
    if ($decoded === null && json_last_error() !== JSON_ERROR_NONE) {
        $decoded = $response;
    }
    return ['status' => $status, 'data' => $decoded];
}

function is_success(array $res): bool
{
    return $res['status'] >= 200 && $res['status'] < 300;
}

/** Converts an upstream failure into a client response without leaking internals. */
function fail_upstream(array $res, string $context): void
{
    error_log("[noggin-api] $context failed with status {$res['status']}: " . json_encode($res['data']));
    $status = $res['status'];
    // Item and stage rules run in the database and explain what was wrong.
    $code = is_array($res['data']) ? ($res['data']['code'] ?? null) : null;
    if ($code === '23514' && is_string($res['data']['message'] ?? null)) {
        fail(400, 'BadRequest', $res['data']['message']);
    }
    if ($status === 409) {
        fail(409, 'Conflict', 'The item conflicts with an existing record.');
    }
    if ($status >= 400 && $status < 500) {
        fail(400, 'BadRequest', 'The request was rejected by the database. Check field values.');
    }
    fail(502, 'UpstreamError', 'The data service is temporarily unavailable.');
}

function uuid_v4(): string
{
    $bytes = random_bytes(16);
    $bytes[6] = chr((ord($bytes[6]) & 0x0f) | 0x40);
    $bytes[8] = chr((ord($bytes[8]) & 0x3f) | 0x80);
    return vsprintf('%s%s-%s-%s-%s-%s%s%s', str_split(bin2hex($bytes), 4));
}

function is_uuid($value): bool
{
    return is_string($value) && preg_match(UUID_PATTERN, $value) === 1;
}

// ---------------------------------------------------------------------------
// Authentication & authorisation
// ---------------------------------------------------------------------------

/** The request path without its query string, for the activity log. */
function request_path(): string
{
    return substr((string) parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH), 0, 300);
}

function get_auth_token(): ?string
{
    $auth = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
    if ($auth === '' && function_exists('apache_request_headers')) {
        $headers = array_change_key_case(apache_request_headers(), CASE_LOWER);
        $auth = $headers['authorization'] ?? '';
        if ($auth === '' && !empty($headers['x-api-key'])) {
            return trim($headers['x-api-key']);
        }
    }
    if ($auth !== '' && preg_match('/^Bearer\s+(\S+)$/i', trim($auth), $m)) {
        return $m[1];
    }
    if (!empty($_SERVER['HTTP_X_API_KEY'])) {
        return trim($_SERVER['HTTP_X_API_KEY']);
    }
    return null;
}

/**
 * @return array{userId:string,boardId:?string,scopes:string[]}
 */
function authenticate(): array
{
    $token = get_auth_token();
    if ($token === null || $token === '') {
        fail(401, 'Unauthorized', 'Missing Authorization header or X-API-Key.');
    }

    if (str_starts_with($token, 'ngn_')) {
        // One database call checks the key (revoked, expired, over its
        // limit), records the request and returns what the key may access.
        $res = supabase_request('/rest/v1/rpc/api_key_begin_request', 'POST', [
            'target_key_hash' => hash('sha256', $token),
            'request_method' => $_SERVER['REQUEST_METHOD'] ?? '',
            'request_path' => request_path(),
            'client_ip' => $_SERVER['REMOTE_ADDR'] ?? null,
        ]);
        if (!is_success($res) || !is_array($res['data'])) {
            error_log('[noggin-api] API key check failed with status ' . $res['status']);
            fail(503, 'ServiceUnavailable', 'Could not check the API key.');
        }
        $check = $res['data'];
        switch ($check['status'] ?? '') {
            case 'ok':
                break;
            case 'expired':
                fail(401, 'Unauthorized', 'This API key has expired.');
            case 'rate_limited':
                header('Retry-After: ' . (int) $check['retry_after']);
                header('X-RateLimit-Limit: ' . (int) $check['limit']);
                header('X-RateLimit-Remaining: 0');
                fail(429, 'TooManyRequests', sprintf(
                    'This API key is limited to %d requests a minute. Retry in %d seconds.',
                    (int) $check['limit'],
                    (int) $check['retry_after']
                ));
            default:
                fail(401, 'Unauthorized', 'Invalid or revoked API key.');
        }
        header('X-RateLimit-Limit: ' . (int) $check['limit']);
        header('X-RateLimit-Remaining: ' . (int) $check['remaining']);
        $GLOBALS['api_request_id'] = (int) $check['request_id'];
        $scopes = is_array($check['scopes'] ?? null) ? $check['scopes'] : ['read'];
        return ['userId' => $check['user_id'], 'boardId' => $check['board_id'], 'scopes' => $scopes];
    }

    $userRes = supabase_request('/auth/v1/user', 'GET', null, ['Authorization: Bearer ' . $token]);
    if ($userRes['status'] === 200 && is_array($userRes['data']) && is_uuid($userRes['data']['id'] ?? null)) {
        return ['userId' => $userRes['data']['id'], 'boardId' => null, 'scopes' => ['read', 'write']];
    }

    fail(401, 'Unauthorized', 'Invalid authorization token.');
}

function has_write_scope(array $context): bool
{
    return (bool) array_intersect($context['scopes'], ['*', 'all', 'write', 'read_write']);
}

/**
 * Stops the request unless the caller may read (or, with $write, edit) the board.
 */
function require_board_access(array $context, string $boardId, bool $write): void
{
    if (!is_uuid($boardId)) {
        fail(404, 'NotFound', 'Board not found.');
    }
    if ($write && !has_write_scope($context)) {
        fail(403, 'Forbidden', 'This API key has read-only permission.');
    }
    if ($context['boardId'] !== null && $context['boardId'] !== $boardId) {
        fail(403, 'Forbidden', 'This API key is not authorised for this board.');
    }

    $res = supabase_request('/rest/v1/rpc/api_board_role', 'POST', [
        'target_user_id' => $context['userId'],
        'target_board_id' => $boardId,
    ]);
    if (!is_success($res)) {
        fail_upstream($res, 'api_board_role');
    }
    $role = is_string($res['data']) ? $res['data'] : null;
    if ($role === null) {
        // Do not reveal whether a board the caller cannot see exists.
        fail(404, 'NotFound', 'Board not found.');
    }
    if ($write && !in_array($role, ['owner', 'editor'], true)) {
        fail(403, 'Forbidden', 'You have view-only access to this board.');
    }
}

/** Loads a task and authorises access to its board. */
function require_item_access(array $context, string $itemId, bool $write): array
{
    if (!is_uuid($itemId)) {
        fail(404, 'NotFound', 'Item not found.');
    }
    $res = supabase_request('/rest/v1/tasks?id=eq.' . $itemId . '&select=*&limit=1');
    if (!is_success($res)) {
        fail_upstream($res, 'load item');
    }
    if (!is_array($res['data']) || count($res['data']) === 0) {
        fail(404, 'NotFound', 'Item not found.');
    }
    $item = $res['data'][0];
    require_board_access($context, $item['board_id'], $write);
    return $item;
}

// ---------------------------------------------------------------------------
// Validation helpers
// ---------------------------------------------------------------------------

function clean_title($value): string
{
    $title = is_string($value) ? trim($value) : '';
    if ($title === '') {
        fail(400, 'BadRequest', 'Item title is required.');
    }
    if (mb_strlen($title) > MAX_TITLE_LENGTH) {
        fail(400, 'BadRequest', 'Item title must be ' . MAX_TITLE_LENGTH . ' characters or fewer.');
    }
    return $title;
}

function clean_enum($value, array $allowed, string $field): string
{
    $normalised = is_string($value) ? strtolower(trim($value)) : '';
    if (!in_array($normalised, $allowed, true)) {
        fail(400, 'BadRequest', "Invalid $field. Allowed: " . implode(', ', $allowed) . '.');
    }
    return $normalised;
}

function clean_string_list($value, string $field): array
{
    if (!is_array($value)) {
        fail(400, 'BadRequest', "$field must be an array of strings.");
    }
    $out = [];
    foreach ($value as $entry) {
        if (is_string($entry) && trim($entry) !== '') {
            $out[] = trim($entry);
        }
    }
    return $out;
}

/**
 * Normalises acceptance criteria to the app's {id, text, is_completed} shape.
 * Accepts plain strings or objects with `text` (and optional id/is_completed).
 */
function clean_acceptance_criteria($value): array
{
    if (!is_array($value)) {
        fail(400, 'BadRequest', 'acceptance_criteria must be an array.');
    }
    $out = [];
    foreach (array_values($value) as $index => $entry) {
        $text = is_string($entry) ? $entry : (is_array($entry) && is_string($entry['text'] ?? null) ? $entry['text'] : '');
        $text = trim($text);
        if ($text === '') {
            continue;
        }
        $id = is_array($entry) && is_string($entry['id'] ?? null) && trim($entry['id']) !== ''
            ? trim($entry['id'])
            : 'crit-' . bin2hex(random_bytes(6)) . '-' . $index;
        $done = is_array($entry) && (($entry['is_completed'] ?? $entry['isCompleted'] ?? false) === true);
        $out[] = ['id' => $id, 'text' => $text, 'is_completed' => $done];
    }
    return $out;
}

function clean_due_at($value): ?string
{
    if ($value === null || $value === '') {
        return null;
    }
    $timestamp = is_string($value) ? strtotime($value) : false;
    if ($timestamp === false) {
        fail(400, 'BadRequest', 'due_at must be an ISO-8601 date.');
    }
    return gmdate('c', $timestamp);
}

function is_http_url(string $value): bool
{
    $scheme = strtolower((string) parse_url($value, PHP_URL_SCHEME));
    return ($scheme === 'https' || $scheme === 'http') && filter_var($value, FILTER_VALIDATE_URL) !== false;
}

/** Checks the id's format; the database checks that it is on the item's board. */
function clean_item_id($value, string $field): string
{
    if (!is_uuid($value)) {
        fail(400, 'BadRequest', "$field must be a valid id.");
    }
    return $value;
}

/**
 * Sets the item's stage: stage_id if given, else the stage named status.
 * The database rejects stages that are not on the item's board.
 */
function apply_stage(array &$payload, array $input): void
{
    if (isset($input['stage_id'])) {
        $payload['stage_id'] = clean_item_id($input['stage_id'], 'stage_id');
    } elseif (is_string($input['status'] ?? null) && trim($input['status']) !== '') {
        $payload['status'] = trim($input['status']);
    }
}

// ---------------------------------------------------------------------------
// Uploads
// ---------------------------------------------------------------------------

/** Returns the canonical MIME type of an allowed image, or null. */
function detect_image_type(string $bytes): ?string
{
    if (function_exists('finfo_open')) {
        $finfo = finfo_open(FILEINFO_MIME_TYPE);
        $mime = finfo_buffer($finfo, $bytes) ?: null;
        finfo_close($finfo);
        return isset(ALLOWED_IMAGE_TYPES[$mime]) ? $mime : null;
    }
    $signatures = [
        "\x89PNG\r\n\x1a\n" => 'image/png',
        "\xFF\xD8\xFF" => 'image/jpeg',
        'GIF87a' => 'image/gif',
        'GIF89a' => 'image/gif',
    ];
    foreach ($signatures as $magic => $mime) {
        if (str_starts_with($bytes, $magic)) {
            return $mime;
        }
    }
    if (substr($bytes, 0, 4) === 'RIFF' && substr($bytes, 8, 4) === 'WEBP') {
        return 'image/webp';
    }
    return null;
}

/**
 * The path inside the private task-attachments bucket that $url refers to,
 * or null for any other URL. Stored attachment URLs identify a file; they do
 * not open it.
 */
function attachment_path(string $url): ?string
{
    if (!preg_match('#/storage/v1/object/(?:public/|authenticated/|sign/)?task-attachments/([^?\#]+)#', $url, $m)) {
        return null;
    }
    $path = rawurldecode($m[1]);
    return str_contains($path, '..') ? null : $path;
}

/** A link to a stored attachment that works for ATTACHMENT_LINK_SECONDS. */
function signed_attachment_url(string $path): string
{
    global $CONFIG;

    $encoded = implode('/', array_map('rawurlencode', explode('/', $path)));
    $res = supabase_request(
        '/storage/v1/object/sign/task-attachments/' . $encoded,
        'POST',
        ['expiresIn' => ATTACHMENT_LINK_SECONDS]
    );
    if (!is_success($res) || !is_string($res['data']['signedURL'] ?? null)) {
        fail_upstream($res, 'sign attachment');
    }
    return $CONFIG['url'] . '/storage/v1' . $res['data']['signedURL'];
}

/** Validates image bytes and stores them; returns upload metadata. */
function store_image(string $boardId, string $bytes, string $fileName): array
{
    global $CONFIG;

    if ($bytes === '') {
        fail(400, 'BadRequest', 'No image data received.');
    }
    if (strlen($bytes) > MAX_UPLOAD_BYTES) {
        fail(413, 'PayloadTooLarge', 'Images must be 10 MB or smaller.');
    }
    $mime = detect_image_type($bytes);
    if ($mime === null) {
        fail(415, 'UnsupportedMediaType', 'Only PNG, JPEG, GIF and WebP images are accepted.');
    }

    $storagePath = $boardId . '/pre_uploads/' . uuid_v4() . '.' . ALLOWED_IMAGE_TYPES[$mime];
    $res = supabase_request(
        '/storage/v1/object/task-attachments/' . $storagePath,
        'POST',
        $bytes,
        ['Content-Type: ' . $mime]
    );
    if (!is_success($res)) {
        fail_upstream($res, 'storage upload');
    }

    return [
        // Store `url` on the item; open the file with `download_url`.
        'url' => $CONFIG['url'] . '/storage/v1/object/public/task-attachments/' . $storagePath,
        'download_url' => signed_attachment_url($storagePath),
        'download_url_expires_in' => ATTACHMENT_LINK_SECONDS,
        'fileName' => basename($fileName) ?: 'upload.' . ALLOWED_IMAGE_TYPES[$mime],
        'mimeType' => $mime,
        'size' => strlen($bytes),
    ];
}

function decode_base64_image(string $value): string
{
    $clean = trim($value);
    if (preg_match('#^data:[^;]+;base64,(.*)$#is', $clean, $m)) {
        $clean = $m[1];
    }
    $bytes = base64_decode(str_replace(' ', '+', $clean), true);
    if ($bytes === false) {
        fail(400, 'BadRequest', 'Image data is not valid base64.');
    }
    return $bytes;
}

/** Resolves attachment entries (URLs or base64 images) into stored URLs. */
function resolve_attachments($raw, string $boardId): array
{
    if (!is_array($raw)) {
        return [];
    }
    $urls = [];
    foreach ($raw as $entry) {
        if (is_array($entry) && isset($entry['url'])) {
            $entry = $entry['url'];
        }
        if (is_string($entry)) {
            $value = trim($entry);
            if (str_starts_with($value, 'data:')) {
                $urls[] = store_image($boardId, decode_base64_image($value), 'attachment')['url'];
            } elseif (is_http_url($value)) {
                $urls[] = $value;
            } else {
                fail(400, 'BadRequest', 'Attachments must be http(s) URLs or base64 image data.');
            }
        } elseif (is_array($entry) && isset($entry['base64']) && is_string($entry['base64'])) {
            $name = (string) ($entry['fileName'] ?? $entry['file_name'] ?? 'attachment');
            $urls[] = store_image($boardId, decode_base64_image($entry['base64']), $name)['url'];
        }
    }
    return $urls;
}

// ---------------------------------------------------------------------------
// Routing
// ---------------------------------------------------------------------------

$uri = (string) parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
$uri = preg_replace('#^/noggin#', '', $uri);
$uri = preg_replace('#^/api(/v1)?#', '', $uri);
$uri = '/' . trim($uri, '/');
$method = $_SERVER['REQUEST_METHOD'];
$rawInput = (string) file_get_contents('php://input');
$jsonInput = json_decode($rawInput, true);
if (!is_array($jsonInput)) {
    $jsonInput = [];
}

if ($uri === '/' || $uri === '/health') {
    respond(200, ['status' => 'ok', 'service' => 'noggin-php-api', 'version' => API_VERSION, 'timestamp' => gmdate('c')]);
}

if ($CONFIG['url'] === '' || $CONFIG['service_key'] === '') {
    error_log('[noggin-api] SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be configured.');
    fail(503, 'ServiceUnavailable', 'The API is not configured.');
}

$ID = '([0-9a-fA-F-]{36})';

// GET /boards
if ($uri === '/boards' && $method === 'GET') {
    $context = authenticate();
    if ($context['boardId'] !== null) {
        $boardIds = [$context['boardId']];
    } else {
        $owned = supabase_request('/rest/v1/boards?owner_id=eq.' . $context['userId'] . '&select=id');
        $member = supabase_request('/rest/v1/board_members?user_id=eq.' . $context['userId'] . '&select=board_id');
        if (!is_success($owned) || !is_success($member)) {
            fail_upstream(is_success($owned) ? $member : $owned, 'list boards');
        }
        $boardIds = array_unique(array_merge(
            array_column($owned['data'] ?: [], 'id'),
            array_column($member['data'] ?: [], 'board_id')
        ));
    }
    if (count($boardIds) === 0) {
        respond(200, ['boards' => [], 'count' => 0]);
    }
    $res = supabase_request('/rest/v1/boards?id=in.(' . implode(',', $boardIds) . ')&select=*&order=name.asc');
    if (!is_success($res)) {
        fail_upstream($res, 'list boards');
    }
    respond(200, ['boards' => $res['data'], 'count' => count($res['data'])]);
}

// GET /boards/{id}
if (preg_match("#^/boards/$ID$#", $uri, $m) && $method === 'GET') {
    $context = authenticate();
    require_board_access($context, $m[1], false);
    $board = supabase_request('/rest/v1/boards?id=eq.' . $m[1] . '&select=*&limit=1');
    $stages = supabase_request('/rest/v1/stages?board_id=eq.' . $m[1] . '&select=*&order=sort_order.asc');
    if (!is_success($board) || !is_success($stages) || empty($board['data'])) {
        fail(404, 'NotFound', 'Board not found.');
    }
    $result = $board['data'][0];
    $result['stages'] = $stages['data'];
    respond(200, ['board' => $result]);
}

// GET /boards/{id}/items
if (preg_match("#^/boards/$ID/items$#", $uri, $m) && $method === 'GET') {
    $context = authenticate();
    require_board_access($context, $m[1], false);

    $path = '/rest/v1/tasks?board_id=eq.' . $m[1] . '&select=*';
    if (!empty($_GET['item_type'])) {
        $path .= '&item_type=eq.' . clean_enum($_GET['item_type'], ALLOWED_ITEM_TYPES, 'item_type');
    }
    if (!empty($_GET['priority'])) {
        $path .= '&priority=eq.' . clean_enum($_GET['priority'], ALLOWED_PRIORITIES, 'priority');
    }
    if (!empty($_GET['status']) && is_string($_GET['status'])) {
        $path .= '&status=eq.' . rawurlencode($_GET['status']);
    }
    if (!empty($_GET['parent_task_id'])) {
        if (!is_uuid($_GET['parent_task_id'])) {
            fail(400, 'BadRequest', 'parent_task_id must be a valid item id.');
        }
        $path .= '&parent_task_id=eq.' . $_GET['parent_task_id'];
    }
    if (!empty($_GET['search']) && is_string($_GET['search'])) {
        // Strip PostgREST filter syntax so the term cannot alter the query.
        $term = rawurlencode(preg_replace('/[^\p{L}\p{N}\s_-]/u', '', $_GET['search']));
        $path .= '&or=(title.ilike.*' . $term . '*,description.ilike.*' . $term . '*)';
    }
    $path .= '&order=sort_order.asc,created_at.desc';
    $limit = min(max((int) ($_GET['limit'] ?? 100), 1), 500);
    $offset = max((int) ($_GET['offset'] ?? 0), 0);

    $res = supabase_request($path, 'GET', null, ['Range: ' . $offset . '-' . ($offset + $limit - 1)]);
    if (!is_success($res)) {
        fail_upstream($res, 'list items');
    }
    respond(200, ['items' => $res['data'], 'count' => count($res['data']), 'limit' => $limit, 'offset' => $offset]);
}

// POST /boards/{id}/uploads
if (preg_match("#^/boards/$ID/uploads$#", $uri, $m) && $method === 'POST') {
    $context = authenticate();
    require_board_access($context, $m[1], true);

    $bytes = null;
    $fileName = 'upload';
    if (!empty($_FILES)) {
        $uploaded = $_FILES[array_key_first($_FILES)];
        if (($uploaded['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_OK && is_uploaded_file($uploaded['tmp_name'])) {
            $bytes = (string) file_get_contents($uploaded['tmp_name']);
            $fileName = (string) ($uploaded['name'] ?? $fileName);
        }
    }
    $base64 = $jsonInput['base64'] ?? $jsonInput['image'] ?? $jsonInput['data'] ?? $jsonInput['file'] ?? null;
    if ($bytes === null && is_string($base64) && $base64 !== '') {
        $bytes = decode_base64_image($base64);
        $fileName = (string) ($jsonInput['fileName'] ?? $jsonInput['file_name'] ?? $fileName);
    }
    if ($bytes === null && $rawInput !== '' && stripos($_SERVER['CONTENT_TYPE'] ?? '', 'application/json') === false) {
        $bytes = $rawInput;
        $fileName = (string) ($_GET['fileName'] ?? $_GET['filename'] ?? $fileName);
    }
    if ($bytes === null) {
        fail(400, 'BadRequest', 'Provide a multipart file, JSON {"base64": "..."}, or raw image bytes.');
    }

    respond(201, ['success' => true] + store_image($m[1], $bytes, $fileName));
}

// POST /boards/{id}/(items|stories|bugs|epics)
if (preg_match("#^/boards/$ID/(items|stories|bugs|epics)$#", $uri, $m) && $method === 'POST') {
    $context = authenticate();
    $boardId = $m[1];
    require_board_access($context, $boardId, true);

    $defaults = ['items' => 'task', 'stories' => 'story', 'bugs' => 'bug', 'epics' => 'epic'];
    $now = gmdate('c');
    $payload = [
        'id' => is_uuid($jsonInput['id'] ?? null) ? $jsonInput['id'] : uuid_v4(),
        'board_id' => $boardId,
        'title' => clean_title($jsonInput['title'] ?? null),
        'description' => is_string($jsonInput['description'] ?? null) ? trim($jsonInput['description']) : null,
        'priority' => clean_enum($jsonInput['priority'] ?? 'medium', ALLOWED_PRIORITIES, 'priority'),
        'item_type' => clean_enum($jsonInput['item_type'] ?? $defaults[$m[2]], ALLOWED_ITEM_TYPES, 'item_type'),
        'sort_order' => 0,
        'created_by' => $context['userId'],
        'updated_by' => $context['userId'],
        'created_at' => $now,
        'updated_at' => $now,
    ];
    if (isset($jsonInput['story_points']) && is_numeric($jsonInput['story_points'])) {
        $payload['story_points'] = (int) $jsonInput['story_points'];
    }
    // Without a stage, the database uses the board's first one.
    apply_stage($payload, $jsonInput);
    if (!empty($jsonInput['parent_task_id'])) {
        $payload['parent_task_id'] = clean_item_id($jsonInput['parent_task_id'], 'parent_task_id');
    }
    if (isset($jsonInput['acceptance_criteria'])) {
        $payload['acceptance_criteria'] = clean_acceptance_criteria($jsonInput['acceptance_criteria']);
    }
    if (isset($jsonInput['tags'])) {
        $payload['task_tags'] = clean_string_list($jsonInput['tags'], 'tags');
    }
    if (isset($jsonInput['due_at'])) {
        $payload['due_at'] = clean_due_at($jsonInput['due_at']);
    }
    $attachments = resolve_attachments($jsonInput['attachment_urls'] ?? $jsonInput['attachments'] ?? [], $boardId);
    if ($attachments) {
        $payload['attachment_urls'] = $attachments;
    }

    $res = supabase_request('/rest/v1/tasks', 'POST', $payload);
    if (!is_success($res)) {
        fail_upstream($res, 'create item');
    }
    respond(201, ['success' => true, 'item' => $res['data'][0] ?? $payload]);
}

// GET /items/{id}  (with comments and child items)
if (preg_match("#^/items/$ID$#", $uri, $m) && $method === 'GET') {
    $context = authenticate();
    $item = require_item_access($context, $m[1], false);
    $comments = supabase_request('/rest/v1/task_comments?task_id=eq.' . $m[1] . '&select=*&order=created_at.asc');
    $children = supabase_request(
        '/rest/v1/tasks?parent_task_id=eq.' . $m[1]
        . '&select=id,title,item_type,status,priority,story_points,sort_order&order=sort_order.asc'
    );
    if (!is_success($comments) || !is_success($children)) {
        fail_upstream(is_success($comments) ? $children : $comments, 'load item details');
    }
    $item['comments'] = $comments['data'];
    $item['child_items'] = $children['data'];
    respond(200, ['item' => $item]);
}

// GET /items/{id}/comments
if (preg_match("#^/items/$ID/comments$#", $uri, $m) && $method === 'GET') {
    $context = authenticate();
    require_item_access($context, $m[1], false);
    $res = supabase_request('/rest/v1/task_comments?task_id=eq.' . $m[1] . '&select=*&order=created_at.asc');
    if (!is_success($res)) {
        fail_upstream($res, 'list comments');
    }
    respond(200, ['comments' => $res['data'], 'count' => count($res['data'])]);
}

// GET /items/{id}/attachments: links that open the item's attachments
if (preg_match("#^/items/$ID/attachments$#", $uri, $m) && $method === 'GET') {
    $context = authenticate();
    $item = require_item_access($context, $m[1], false);
    $attachments = [];
    foreach ($item['attachment_urls'] ?? [] as $url) {
        if (!is_string($url)) {
            continue;
        }
        $path = attachment_path($url);
        // Only sign files stored under this item's board, so a URL copied
        // from another board cannot be used to read that board's files.
        $ownFile = $path !== null && str_starts_with($path, $item['board_id'] . '/');
        $attachments[] = [
            'url' => $url,
            'download_url' => $ownFile ? signed_attachment_url($path) : ($path === null ? $url : null),
        ];
    }
    respond(200, [
        'attachments' => $attachments,
        'count' => count($attachments),
        'download_url_expires_in' => ATTACHMENT_LINK_SECONDS,
    ]);
}

// POST /items/{id}/comments
if (preg_match("#^/items/$ID/comments$#", $uri, $m) && $method === 'POST') {
    $context = authenticate();
    $item = require_item_access($context, $m[1], true);
    $body = is_string($jsonInput['body'] ?? null) ? trim($jsonInput['body']) : '';
    if ($body === '' || mb_strlen($body) > 5000) {
        fail(400, 'BadRequest', 'Comment "body" is required and must be 5000 characters or fewer.');
    }
    $res = supabase_request('/rest/v1/task_comments', 'POST', [
        'task_id' => $m[1],
        'board_id' => $item['board_id'],
        'author_id' => $context['userId'],
        'body' => $body,
    ]);
    if (!is_success($res)) {
        fail_upstream($res, 'add comment');
    }
    respond(201, ['success' => true, 'comment' => $res['data'][0] ?? null]);
}

// PATCH /items/{id}
if (preg_match("#^/items/$ID$#", $uri, $m) && $method === 'PATCH') {
    $context = authenticate();
    $item = require_item_access($context, $m[1], true);

    $updates = ['updated_at' => gmdate('c'), 'updated_by' => $context['userId']];
    if (array_key_exists('title', $jsonInput)) {
        $updates['title'] = clean_title($jsonInput['title']);
    }
    if (array_key_exists('description', $jsonInput)) {
        $updates['description'] = is_string($jsonInput['description']) ? trim($jsonInput['description']) : null;
    }
    apply_stage($updates, $jsonInput);
    if (isset($jsonInput['priority'])) {
        $updates['priority'] = clean_enum($jsonInput['priority'], ALLOWED_PRIORITIES, 'priority');
    }
    if (isset($jsonInput['item_type'])) {
        $updates['item_type'] = clean_enum($jsonInput['item_type'], ALLOWED_ITEM_TYPES, 'item_type');
    }
    if (array_key_exists('story_points', $jsonInput)) {
        $updates['story_points'] = is_numeric($jsonInput['story_points']) ? (int) $jsonInput['story_points'] : null;
    }
    if (isset($jsonInput['sort_order']) && is_numeric($jsonInput['sort_order'])) {
        $updates['sort_order'] = (int) $jsonInput['sort_order'];
    }
    if (array_key_exists('parent_task_id', $jsonInput)) {
        $updates['parent_task_id'] = $jsonInput['parent_task_id'] === null
            ? null
            : clean_item_id($jsonInput['parent_task_id'], 'parent_task_id');
    }
    if (isset($jsonInput['acceptance_criteria'])) {
        $updates['acceptance_criteria'] = clean_acceptance_criteria($jsonInput['acceptance_criteria']);
    }
    if (isset($jsonInput['tags'])) {
        $updates['task_tags'] = clean_string_list($jsonInput['tags'], 'tags');
    }
    if (array_key_exists('due_at', $jsonInput)) {
        $updates['due_at'] = clean_due_at($jsonInput['due_at']);
    }
    $rawAttachments = $jsonInput['attachment_urls'] ?? $jsonInput['attachments'] ?? null;
    if ($rawAttachments !== null) {
        $updates['attachment_urls'] = resolve_attachments($rawAttachments, $item['board_id']);
    }

    $res = supabase_request('/rest/v1/tasks?id=eq.' . $m[1], 'PATCH', $updates);
    if (!is_success($res)) {
        fail_upstream($res, 'update item');
    }
    respond(200, ['success' => true, 'item' => $res['data'][0] ?? null]);
}

// DELETE /items/{id}
if (preg_match("#^/items/$ID$#", $uri, $m) && $method === 'DELETE') {
    $context = authenticate();
    require_item_access($context, $m[1], true);
    $res = supabase_request('/rest/v1/tasks?id=eq.' . $m[1], 'DELETE', null, ['Prefer: return=minimal']);
    if (!is_success($res)) {
        fail_upstream($res, 'delete item');
    }
    respond(200, ['success' => true, 'deleted_id' => $m[1]]);
}

fail(404, 'NotFound', 'Endpoint not found.');
