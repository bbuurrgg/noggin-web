// API keys: the per-request check, limits, expiry and the activity log
// (supabase/migrations/20261221000000_api_key_limits_and_activity.sql).
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';

import { admin, api, createBoard, createKey, createUser, sleep } from './support.mjs';

describe('API keys', () => {
  let owner;
  let board;

  before(async () => {
    owner = await createUser('keys');
    board = await createBoard(owner, 'Keys');
  });

  it('accepts a valid key and reports the remaining limit', async () => {
    const key = await createKey(owner);
    const r = await api('GET', `/boards/${board}/items`, { as: key });
    assert.equal(r.status, 200);
    assert.equal(r.headers.get('x-ratelimit-limit'), '120');
    assert.equal(r.headers.get('x-ratelimit-remaining'), '119');
  });

  it('treats filter syntax in search text as plain text', async () => {
    // If the text reached the filter unescaped, "id.neq.0" would match this.
    await api('POST', `/boards/${board}/items`, { as: owner, body: { title: 'Visible' } });
    const key = await createKey(owner);
    const r = await api('GET', `/boards/${board}/items?search=${encodeURIComponent('a),id.neq.0,(b')}`, { as: key });
    assert.equal(r.status, 200);
    assert.deepEqual(r.body.items, []);
  });

  it('records each request with its response status', async () => {
    const key = await createKey(owner);
    await api('GET', `/boards/${board}/items`, { as: key });
    // The status is stored after the response is sent.
    let log = [];
    for (let attempt = 0; attempt < 20 && log[0]?.status == null; attempt++) {
      await sleep(100);
      log = await admin(`/api_key_requests?key_id=eq.${key.id}&select=method,path,status`);
    }
    assert.equal(log.length, 1);
    assert.equal(log[0].method, 'GET');
    assert.match(log[0].path, new RegExp(`/boards/${board}/items$`));
    assert.equal(log[0].status, 200);
  });

  it('answers 429 with Retry-After over the limit', async () => {
    const key = await createKey(owner);
    await admin(`/api_keys?id=eq.${key.id}`, { method: 'PATCH', body: { rate_limit_per_minute: 2 } });
    await api('GET', '/boards', { as: key });
    await api('GET', '/boards', { as: key });
    const r = await api('GET', '/boards', { as: key });
    assert.equal(r.status, 429);
    assert.equal(r.body.error, 'TooManyRequests');
    assert.ok(Number(r.headers.get('retry-after')) >= 1);
  });

  it('refuses an expired key and says why', async () => {
    const key = await createKey(owner);
    await admin(`/api_keys?id=eq.${key.id}`, {
      method: 'PATCH',
      body: { expires_at: new Date(Date.now() - 1000).toISOString() },
    });
    const r = await api('GET', '/boards', { as: key });
    assert.equal(r.status, 401);
    assert.match(r.body.message, /expired/);
  });

  it('refuses a revoked or unknown key', async () => {
    const key = await createKey(owner);
    await admin(`/api_keys?id=eq.${key.id}`, { method: 'PATCH', body: { revoked_at: new Date().toISOString() } });
    assert.equal((await api('GET', '/boards', { as: key })).status, 401);
    assert.equal((await api('GET', '/boards', { as: { token: 'ngn_live_unknown' } })).status, 401);
  });

  it('refuses a request without credentials', async () => {
    assert.equal((await api('GET', '/boards')).status, 401);
  });
});
