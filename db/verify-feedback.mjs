import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { neon } from '@neondatabase/serverless';
import { manageReview, refreshExamples, reviewedExamplesFor, reviewNext, submitFeedback } from '../src/server/feedback.mjs';

const db = process.env.GULKEY_TEST_DATABASE_URL;
if (!db) throw new Error('A GulKey test database URL is required');
const sql = neon(db);
const migration = await readFile(new URL('./001_translation_feedback.sql', import.meta.url), 'utf8');
await sql.transaction(migration.split(';').map(command => command.trim()).filter(Boolean).map(command => sql.query(command)));
const env = { DATABASE_URL: db, GEMINI_API_KEY: 'mock', GULKEY_PREVIEW_TOKEN: 'test-beta', GULKEY_REVIEW_TOKEN: 'test-review' };
const request = (body, token = 'test-beta') => new Request('https://test.invalid', {
  method: 'POST', headers: { authorization: 'Bearer ' + token, 'content-type': 'application/json' },
  body: JSON.stringify(body),
});
const feedback = { consent: true, from: 'tr', to: 'en', source: 'Yarın beni arar mısın?', original: 'Will you call tomorrow?', correction: 'Could you call me tomorrow?' };
const scheduled = [];
const schedule = task => scheduled.push(task);
try {
  assert.equal((await submitFeedback(request({ ...feedback, consent: false }), env, schedule)).status, 400);
  assert.equal((await manageReview(request({ action: 'list' }), env)).status, 401);
  assert.equal((await submitFeedback(request(feedback), env, schedule)).status, 202);
  assert.equal((await submitFeedback(request(feedback), env, schedule)).status, 202);
  assert.equal(scheduled.length, 2);
  const [count] = await sql`SELECT count(*)::int AS count FROM translation_feedback WHERE source=${feedback.source}`;
  assert.equal(count.count, 1);

  const reviewModel = async () => Response.json({ candidates: [{
    finishReason: 'STOP', content: { parts: [{ text: '{"preference":"correction","reason":"tone"}' }] },
  }] });
  const reviewed = await Promise.all([reviewNext(env, reviewModel), reviewNext(env, reviewModel)]);
  assert.equal(reviewed.filter(Boolean).length, 1);
  const list = await manageReview(request({ action: 'list' }, 'test-review'), env);
  const { candidates } = await list.json();
  const item = candidates.find(row => row.source === feedback.source);
  assert.equal(item.review.reason, 'tone');
  const before = await manageReview(request({ action: 'export' }, 'test-review'), env);
  assert.equal((await before.json()).examples.some(row => row.source === feedback.source), false);
  assert.equal((await manageReview(request({ action: 'approve', id: item.id }, 'test-review'), env)).status, 200);
  await refreshExamples(env);
  assert.deepEqual(reviewedExamplesFor('Yarın beni tekrar arar mısın?', 'tr', 'en'), [
    { source: feedback.source, translation: feedback.correction },
  ]);
  assert.deepEqual(reviewedExamplesFor('Yarın beni tekrar arar mısın?', 'tr', 'ru'), []);
  console.log('PostgreSQL verified: consent, deduplication, worker lease, human approval, approved examples.');
} finally {
  await sql`DELETE FROM translation_feedback WHERE source=${feedback.source} AND original=${feedback.original} AND correction=${feedback.correction}`;
}
