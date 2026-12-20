// Who may do what, route by route. The rules (docs/ENGINEERING.md, "Security
// model", point 3):
// - reads need any role on the board; writes need owner or editor;
// - a board the caller cannot see answers 404, never 403, so its existence
//   does not leak;
// - a key limited to another board, or a read-only key used to write,
//   answers 403.
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';

import { addMember, api, createBoard, createKey, createUser } from './support.mjs';

describe('access', () => {
  const people = {};
  const keys = {};
  let board;
  let otherBoard;
  let item;

  /** A fresh item to delete, so each allowed delete has its own target. */
  const freshItem = async () =>
    (await api('POST', `/boards/${board}/items`, { as: people.owner, body: { title: 'Disposable' } })).body.item.id;

  // [label, method, path builder, body, expected status when allowed]
  const reads = [
    ['read the board', 'GET', () => `/boards/${board}`, undefined, 200],
    ['list its items', 'GET', () => `/boards/${board}/items`, undefined, 200],
    ['read an item', 'GET', () => `/items/${item}`, undefined, 200],
    ['list comments', 'GET', () => `/items/${item}/comments`, undefined, 200],
    ['list attachments', 'GET', () => `/items/${item}/attachments`, undefined, 200],
  ];
  const writes = [
    ['create an item', 'POST', () => `/boards/${board}/items`, { title: 'New' }, 201],
    ['edit an item', 'PATCH', () => `/items/${item}`, { priority: 'high' }, 200],
    ['comment', 'POST', () => `/items/${item}/comments`, { body: 'Looks good' }, 201],
    ['delete an item', 'DELETE', null, undefined, 200],
  ];

  before(async () => {
    for (const role of ['owner', 'editor', 'viewer', 'outsider']) {
      people[role] = await createUser(role);
    }
    board = await createBoard(people.owner, 'Shared');
    otherBoard = await createBoard(people.owner, 'Other');
    await addMember(board, people.editor, 'editor');
    await addMember(board, people.viewer, 'viewer');
    item = (await api('POST', `/boards/${board}/items`, { as: people.owner, body: { title: 'Shared item' } })).body
      .item.id;
    keys.otherBoard = await createKey(people.owner, { boardId: otherBoard });
    keys.readOnly = await createKey(people.owner, { scopes: ['read'] });
    keys.viewerWrite = await createKey(people.viewer);
  });

  async function call(as, method, path, body) {
    const target = path ?? `/items/${await freshItem()}`;
    return api(method, typeof target === 'function' ? target() : target, { as, body });
  }

  for (const [label, method, path, body, allowed] of reads) {
    describe(label, () => {
      for (const role of ['owner', 'editor', 'viewer']) {
        it(`is allowed for the ${role}`, async () => {
          assert.equal((await call(people[role], method, path, body)).status, allowed);
        });
      }
      it('is 404 for an outsider', async () => {
        assert.equal((await call(people.outsider, method, path, body)).status, 404);
      });
      it('is 403 for a key limited to another board', async () => {
        assert.equal((await call(keys.otherBoard, method, path, body)).status, 403);
      });
      it('is allowed for a read-only key', async () => {
        assert.equal((await call(keys.readOnly, method, path, body)).status, allowed);
      });
    });
  }

  for (const [label, method, path, body, allowed] of writes) {
    describe(label, () => {
      for (const role of ['owner', 'editor']) {
        it(`is allowed for the ${role}`, async () => {
          assert.equal((await call(people[role], method, path, body)).status, allowed);
        });
      }
      it('is 403 for a viewer', async () => {
        const r = await call(people.viewer, method, path, body);
        assert.equal(r.status, 403);
        assert.match(r.body.message, /view-only/i);
      });
      it('is 403 for a viewer\'s key', async () => {
        assert.equal((await call(keys.viewerWrite, method, path, body)).status, 403);
      });
      it('is 404 for an outsider', async () => {
        assert.equal((await call(people.outsider, method, path, body)).status, 404);
      });
      it('is 403 for a key limited to another board', async () => {
        assert.equal((await call(keys.otherBoard, method, path, body)).status, 403);
      });
      it('is 403 for a read-only key', async () => {
        const r = await call(keys.readOnly, method, path, body);
        assert.equal(r.status, 403);
        assert.match(r.body.message, /read-only/i);
      });
    });
  }

  describe('listing boards', () => {
    it('shows members the shared board', async () => {
      for (const role of ['owner', 'editor', 'viewer']) {
        const r = await api('GET', '/boards', { as: people[role] });
        assert.equal(r.status, 200);
        assert.ok(r.body.boards.some((b) => b.id === board), role);
      }
    });

    it('hides it from an outsider', async () => {
      const r = await api('GET', '/boards', { as: people.outsider });
      assert.equal(r.status, 200);
      assert.ok(!r.body.boards.some((b) => b.id === board));
    });

    it('shows a board-limited key only its board', async () => {
      const r = await api('GET', '/boards', { as: keys.otherBoard });
      assert.equal(r.status, 200);
      assert.deepEqual(
        r.body.boards.map((b) => b.id),
        [otherBoard]
      );
    });
  });

  describe('ids that do not exist', () => {
    it('are 404 for boards and items', async () => {
      const missing = '00000000-0000-4000-8000-000000000000';
      assert.equal((await api('GET', `/boards/${missing}`, { as: people.owner })).status, 404);
      assert.equal((await api('GET', `/items/${missing}`, { as: people.owner })).status, 404);
      assert.equal((await api('PATCH', `/items/${missing}`, { as: people.owner, body: { title: 'x' } })).status, 404);
      assert.equal((await api('GET', '/boards/not-an-id', { as: people.owner })).status, 404);
    });
  });
});
