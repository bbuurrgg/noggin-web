// Done stage, readiness, resolving and comments, as seen through the API.
// The rules live in the database
// (supabase/migrations/20261222000000_done_stage_and_comment_rules.sql), so
// the API and the app always agree on them.
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';

import { addMember, api, createBoard, createUser } from './support.mjs';

describe('done stage and resolving', () => {
  let owner;
  let viewer;
  let board;
  let doneStage;

  before(async () => {
    owner = await createUser('resolver');
    viewer = await createUser('resolve-viewer');
    board = await createBoard(owner, 'Resolve');
    await addMember(board, viewer, 'viewer');
    const r = await api('GET', `/boards/${board}`, { as: owner });
    doneStage = r.body.board.stages.find((stage) => stage.is_done);
    assert.equal(r.body.board.done_stage_id, doneStage.id);
  });

  const create = (body) => api('POST', `/boards/${board}/items`, { as: owner, body });

  it('marks one stage of the board as done', async () => {
    const r = await api('GET', `/boards/${board}`, { as: owner });
    assert.equal(r.body.board.stages.filter((stage) => stage.is_done).length, 1);
  });

  it('reports whether an item is done and ready to resolve', async () => {
    const story = (await create({ title: 'Story', item_type: 'story' })).body.item;
    assert.equal(story.is_done, false);
    assert.equal(story.ready_to_resolve, false);

    await create({ title: 'Task', parent_task_id: story.id, stage_id: doneStage.id });
    const r = await api('GET', `/items/${story.id}`, { as: owner });
    assert.equal(r.body.item.ready_to_resolve, true);
    assert.equal(r.body.item.child_items[0].is_done, true);
  });

  it('resolves an item into the done stage', async () => {
    const story = (await create({ title: 'To resolve', item_type: 'story' })).body.item;
    const r = await api('POST', `/items/${story.id}/resolve`, { as: owner });
    assert.equal(r.status, 200);
    assert.equal(r.body.item.stage_id, doneStage.id);
    assert.equal(r.body.item.is_done, true);
    assert.equal(r.body.item.updated_by, owner.id);
  });

  it('lets a viewer read but not resolve', async () => {
    const item = (await create({ title: 'Viewed' })).body.item;
    assert.equal((await api('GET', `/items/${item.id}`, { as: viewer })).status, 200);
    const r = await api('POST', `/items/${item.id}/resolve`, { as: viewer });
    assert.equal(r.status, 403);
    assert.equal(r.body.message, 'You have view-only access to this board.');
  });

  it('filters items by stage name', async () => {
    const item = (await create({ title: 'Filtered', stage: doneStage.name.toUpperCase() })).body.item;
    const r = await api('GET', `/boards/${board}/items?stage=${encodeURIComponent(doneStage.name)}`, { as: owner });
    assert.equal(r.status, 200);
    assert.ok(r.body.items.some((row) => row.id === item.id));
    assert.ok(r.body.items.every((row) => row.stage_id === doneStage.id));

    const unknown = await api('GET', `/boards/${board}/items?stage=Nowhere`, { as: owner });
    assert.equal(unknown.status, 400);
    assert.match(unknown.body.message, /no stage named "Nowhere"/);
  });
});

describe('comments', () => {
  let owner;
  let item;

  before(async () => {
    owner = await createUser('commenter');
    const board = await createBoard(owner, 'Comments');
    item = (await api('POST', `/boards/${board}/items`, { as: owner, body: { title: 'Discussed' } })).body.item;
  });

  it('stores trimmed text on the item\'s board', async () => {
    const r = await api('POST', `/items/${item.id}/comments`, { as: owner, body: { body: '  Looks good  ' } });
    assert.equal(r.status, 201);
    assert.equal(r.body.comment.body, 'Looks good');
    assert.equal(r.body.comment.board_id, item.board_id);
    assert.equal(r.body.comment.author_id, owner.id);
  });

  it('rejects blank and overlong comments', async () => {
    for (const body of ['   ', 'x'.repeat(2001)]) {
      const r = await api('POST', `/items/${item.id}/comments`, { as: owner, body: { body } });
      assert.equal(r.status, 400);
      assert.match(r.body.message, /2000 characters or fewer/);
    }
  });
});
