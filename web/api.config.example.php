<?php
// Copy to api.config.php on the server (next to api.php) and fill in values.
// api.config.php is git-ignored and blocked from HTTP access by .htaccess.
// Environment variables with the same names take precedence.
return [
    'SUPABASE_URL' => 'https://your-project.supabase.co',
    // Supabase dashboard > Project Settings > API > service_role secret.
    // Never ship this key in the app or commit it.
    'SUPABASE_SERVICE_ROLE_KEY' => '',
];
