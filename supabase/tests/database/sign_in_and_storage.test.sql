-- Username lookup is server-only, sign-in throttling works and
-- attachments are private.
begin;
select plan(9);

select ok(
  not has_function_privilege('anon', 'public.login_email_for_username(text)', 'execute'),
  'anon cannot turn a username into an email'
);
select ok(
  not has_function_privilege('authenticated', 'public.login_email_for_username(text)', 'execute'),
  'signed-in users cannot turn a username into an email'
);
select ok(
  has_function_privilege('service_role', 'public.login_email_for_username(text)', 'execute'),
  'the sign-in function can look usernames up'
);
select ok(
  not has_function_privilege('anon', 'public.check_username_sign_in(text, text)', 'execute'),
  'anon cannot read the sign-in throttle'
);

-- Throttle: five failures lock the username, other usernames are unaffected.
select ok(public.check_username_sign_in('Alice', '10.0.0.1'), 'first attempt is allowed');
select public.record_username_sign_in('alice', '10.0.0.1', false)
from generate_series(1, 5);
select ok(
  not public.check_username_sign_in('ALICE', '10.0.0.2'),
  'five failures lock the username, whatever the case or IP'
);
select ok(public.check_username_sign_in('bob', '10.0.0.3'), 'other usernames can still sign in');

-- 20 failures from one IP lock that IP for every username.
select public.record_username_sign_in('user' || n, '10.0.0.9', false)
from generate_series(1, 20) as n;
select ok(
  not public.check_username_sign_in('carol', '10.0.0.9'),
  'twenty failures lock the IP address'
);

select is(
  (select public from storage.buckets where id = 'task-attachments'),
  false,
  'the attachments bucket is private'
);

select * from finish();
rollback;
