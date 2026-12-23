<?php
// Copy to api.config.php on the server (next to api.php) and fill in values.
// api.config.php is git-ignored and blocked from HTTP access by .htaccess.
// Environment variables with the same names take precedence.
//
// api.php only forwards requests to the API Edge Function, so this server
// needs no database key. Remove SUPABASE_SERVICE_ROLE_KEY from older copies.
return [
    // The API function: https://<project-ref>.supabase.co/functions/v1/api
    'NOGGIN_API_URL' => 'https://your-project.supabase.co/functions/v1/api',
    // The same value as the function's NOGGIN_PROXY_SECRET secret, so the
    // function trusts the caller IP this server reports. Make one with:
    //   openssl rand -hex 32
    'NOGGIN_PROXY_SECRET' => '',
];
