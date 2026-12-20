// Item and stage rules, as seen through the API. The rules themselves live in
// the database (supabase/migrations/20261220000000_items_by_stage_id.sql);
// these tests check that the API passes them through with clear 400s.
import assert from 'node:assert/strict';
import { before, describe, it } from 'node:test';

import { api, createBoard, createUser } from './support.mjs';

describe('items', () => {
  let owner;
  let main;
  let side;
  let stages;
  let sideStages;

  before(async () => {
    owner = await createUser('items');
    main = await createBoard(owner, 'Main');
    side = await createBoard(owner, 'Side');
    stages = (await api('GET', `/boards/${main}`, { as: owner })).body.board.stages;
    sideStages = (await api('GET', `/boards/${side}`, { as: owner })).body.board.stages;
  });

  it('puts an item without a stage into the first stage and tidies its title', async () => {
    const r = await api('POST', `/boards/${main}/items`, { as: owner, body: { title: '  No   stage ' } });
    assert.equal(r.status, 201);
    assert.equal(r.body.item.status, 'To Do');
    assert.equal(r.body.item.stage_id, stages[0].id);
    assert.equal(r.body.item.title, 'No stage');
  });

  it('accepts a stage id, and the type from the route', async () => {
    const done = stages.find((s) => s.name === 'Done');
    const r = await api('POST', `/boards/${main}/bugs`, { as: owner, body: { title: 'By id', stage_id: done.id } });
    assert.equal(r.status, 201);
    assert.equal(r.body.item.status, 'Done');
    assert.equal(r.body.item.item_type, 'bug');
  });

  it('rejects an unknown stage name with the reason', async () => {
    const r = await api('POST', `/boards/${main}/items`, { as: owner, body: { title: 'Lost', status: 'Todo' } });
    assert.equal(r.status, 400);
    assert.match(r.body.message, /no stage named "Todo"/);
  });

  it('rejects a parent on another board', async () => {
    const elsewhere = await api('POST', `/boards/${side}/items`, { as: owner, body: { title: 'Elsewhere' } });
    const r = await api('POST', `/boards/${main}/items`, {
      as: owner,
      body: { title: 'Child', parent_task_id: elsewhere.body.item.id },
    });
    assert.equal(r.status, 400);
    assert.match(r.body.message, /same board/);
  });

  describe('moving', () => {
    let item;

    before(async () => {
      item = (await api('POST', `/boards/${main}/items`, { as: owner, body: { title: 'Mover' } })).body.item.id;
    });

    it('moves by stage id', async () => {
      const done = stages.find((s) => s.name === 'Done');
      const r = await api('PATCH', `/items/${item}`, { as: owner, body: { stage_id: done.id } });
      assert.equal(r.status, 200);
      assert.equal(r.body.item.status, 'Done');
    });

    it('moves by stage name, ignoring case', async () => {
      const r = await api('PATCH', `/items/${item}`, { as: owner, body: { status: 'in progress' } });
      assert.equal(r.status, 200);
      assert.equal(r.body.item.status, 'In Progress');
    });

    it('rejects a stage from another board', async () => {
      const r = await api('PATCH', `/items/${item}`, { as: owner, body: { stage_id: sideStages[0].id } });
      assert.equal(r.status, 400);
    });

    it('rejects making an item its own parent', async () => {
      const r = await api('PATCH', `/items/${item}`, { as: owner, body: { parent_task_id: item } });
      assert.equal(r.status, 400);
      assert.match(r.body.message, /own parent/);
    });
  });
});
