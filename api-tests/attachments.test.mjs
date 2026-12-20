// Private attachments: uploads, signed links and the same-board rule
// (supabase/migrations/20261219000000_private_attachments_and_username_sign_in.sql).
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';

import { api, createBoard, createUser } from './support.mjs';

// A 1x1 transparent PNG.
const png =
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

describe('attachments', () => {
  let owner;
  let boardA;
  let boardB;
  let upload;

  before(async () => {
    owner = await createUser('files');
    boardA = await createBoard(owner, 'Files A');
    boardB = await createBoard(owner, 'Files B');
    upload = await api('POST', `/boards/${boardA}/uploads`, {
      as: owner,
      body: { fileName: 'dot.png', base64: png, mimeType: 'image/png' },
    });
  });

  it('returns the file URL and a signed link for an upload', () => {
    assert.equal(upload.status, 201);
    assert.ok(upload.body.url);
    assert.ok(upload.body.download_url);
  });

  it('keeps the stored URL private and lets the signed link open the image', async () => {
    assert.ok((await fetch(upload.body.url)).status >= 400);
    const file = await fetch(upload.body.download_url);
    assert.equal(file.status, 200);
    assert.equal(file.headers.get('content-type'), 'image/png');
  });

  it('answers 415 for a file that is not an image', async () => {
    const r = await api('POST', `/boards/${boardA}/uploads`, {
      as: owner,
      body: { fileName: 'x.png', base64: Buffer.from('not an image').toString('base64'), mimeType: 'image/png' },
    });
    assert.equal(r.status, 415);
    assert.equal(r.body.error, 'UnsupportedMediaType');
  });

  it('gives working links for an item\'s own files', async () => {
    const item = await api('POST', `/boards/${boardA}/items`, {
      as: owner,
      body: { title: 'With file', attachment_urls: [upload.body.url] },
    });
    const r = await api('GET', `/items/${item.body.item.id}/attachments`, { as: owner });
    assert.equal(r.status, 200);
    const link = r.body.attachments[0].download_url;
    assert.ok(link);
    assert.equal((await fetch(link)).status, 200);
  });

  it('does not sign a file copied from another board', async () => {
    const item = await api('POST', `/boards/${boardB}/items`, {
      as: owner,
      body: { title: 'Borrowed', attachment_urls: [upload.body.url] },
    });
    const r = await api('GET', `/items/${item.body.item.id}/attachments`, { as: owner });
    assert.equal(r.status, 200);
    assert.equal(r.body.attachments[0].download_url, null);
  });
});
