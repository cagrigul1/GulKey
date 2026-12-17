import { test } from 'node:test';
import assert from 'node:assert/strict';
import { translate } from './translation.mjs';

const env = { GEMINI_API_KEY: 'server-only-test-key', GULKEY_PREVIEW_TOKEN: 'preview' };
const request = (data, auth = 'Bearer preview') => new Request('https://example.test/translate', {
  method: 'POST', headers: { 'content-type': 'application/json', authorization: auth },
  body: JSON.stringify(data),
});
const input = { text: 'Nasılsın?', from: 'tr', to: 'en' };
const answer = (raw, finishReason = 'STOP') => Response.json({
  candidates: [{ finishReason, content: { parts: [{ text: JSON.stringify(raw) }] } }],
});

test('blocks missing credentials before reaching Google', async () => {
  const response = await translate(request(input, ''), env, () => assert.fail('upstream called'));
  assert.equal(response.status, 401);
});

test('rejects invalid languages and excessive text before calling Google', async () => {
  for (const data of [{ ...input, to: 'xx' }, { ...input, text: 'a'.repeat(2401) }]) {
    assert.equal((await translate(request(data), env, () => assert.fail('upstream called'))).status, 400);
  }
});

test('sends the server credential only to Gemini and returns a structured result', async () => {
  const response = await translate(request(input), env, async (url, config) => {
    assert.equal(new URL(url).host, 'generativelanguage.googleapis.com');
    assert.equal(config.headers['x-goog-api-key'], env.GEMINI_API_KEY);
    assert.equal(JSON.parse(JSON.parse(config.body).contents[0].parts[0].text).text, input.text);
    return answer({ translation: 'How are you?', sourceLanguage: 'tr' });
  });
  assert.deepEqual(await response.json(), { translation: 'How are you?', sourceLanguage: 'tr' });
});

test('never sends a guessed translation or truncated result to the keyboard', async () => {
  const body = { text: '???', from: 'auto', to: 'tr' };
  const unknown = await translate(request(body), env, () => answer({ translation: '', sourceLanguage: 'unknown' }));
  assert.equal(unknown.status, 422);
  const partial = await translate(request(input), env, () => answer({ translation: 'How are', sourceLanguage: 'tr' }, 'MAX_TOKENS'));
  assert.equal(partial.status, 502);
});

test('returns provider rate limits without exposing provider details', async () => {
  const response = await translate(request(input), env, () => new Response(env.GEMINI_API_KEY, { status: 429 }));
  assert.equal(response.status, 429);
  assert.deepEqual(await response.json(), { error: 'unavailable' });
});

test('reuses an exact approved correction online without regenerating it', async () => {
  const response = await translate(request({ ...input, approvedTranslation: 'How’s it going?' }),
    env, () => assert.fail('an exact correction should not invoke the model'));
  assert.deepEqual(await response.json(), { translation: 'How’s it going?', sourceLanguage: 'tr' });
});
