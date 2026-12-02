import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createTelegramBotApi } from '../host/telegram-bot-api.mjs';
import { configureTelegramHost } from '../host/telegram-setup.mjs';
import { createProfileStore } from '../host/profile-store.mjs';

const token = '123456789:ABCDEFGHIJKLMNOPQRSTUVWXYZ_123456';
const response = (payload, status = 200) => new Response(JSON.stringify(payload), {
  status,
  headers: { 'content-type': 'application/json' },
});

test('setup rejects webhooks and the configured bot writes only trusted commands', async () => {
  const appRoot = await mkdtemp(join(tmpdir(), 'buildbook-telegram-setup-'));
  try {
    const envFile = join(appRoot, '.env');
    const original = 'BUILDBOOK_TELEGRAM_ENABLED=false\n';
    await writeFile(envFile, original, { mode: 0o600 });
    const env = {};
    const profilePath = join(appRoot, 'profile.json');
    const profileStore = createProfileStore(profilePath);
    let webhookUrl = 'https://other.example/private-webhook';
    const committed = Promise.withResolvers();
    const replies = [];
    const update = (id, user) => ({ update_id: id, message: {
      message_id: id, from: { id: user }, chat: { id: user, type: 'private' }, text: 'закупка 250 SSD',
    } });
    const options = {
      appRoot, env, token, userId: '1001', profilePath, profileStore,
      getCommandSettings: async () => ({ expense: true }),
      onEvent: event => { if (event.action === 'telegram_operation_committed') committed.resolve(); },
      onError: error => committed.reject(error),
      fetchImpl: async (url, request) => {
        const target = new URL(url);
        const method = target.pathname.split('/').at(-1);
        if (method === 'getMe') {
          return response({ ok: true, result: { id: 123456789, is_bot: true, first_name: 'Buildbook' } });
        }
        if (method === 'getUpdates') {
          assert.equal(request.redirect, 'error');
          const result = target.searchParams.has('offset') ? [] : [update(5, 2002), update(6, 1001)];
          return response({ ok: true, result });
        }
        if (method === 'sendMessage') {
          replies.push(JSON.parse(request.body));
          return response({ ok: true, result: { message_id: 7 } });
        }
        assert.equal(method, 'getWebhookInfo');
        return response({ ok: true, result: { url: webhookUrl } });
      },
    };
    await assert.rejects(configureTelegramHost(options), error => {
      assert.equal(error.code, 'TELEGRAM_WEBHOOK_ACTIVE');
      assert.equal(error.message.includes(webhookUrl), false);
      return true;
    });
    assert.equal(await readFile(envFile, 'utf8'), original);
    assert.deepEqual(env, {});

    webhookUrl = '';
    const configured = await configureTelegramHost(options);
    assert.equal(configured.bot.id, '123456789');
    assert.equal(configured.telegram.service.running, false);
    assert.equal(env.BUILDBOOK_TELEGRAM_ALLOWED_USER_IDS, '1001');
    assert.equal(env.BUILDBOOK_TELEGRAM_ENABLED, 'false');
    await profileStore.write({
      state: { tx: [], accounts: [{ id: 'cash' }], categories: { e: { 'Общие расходы': ['Еда'] } } },
      logs: [],
      photos: {},
    }, 0);
    const timer = setTimeout(() => committed.reject(new Error('Telegram command did not complete')), 5000);
    try {
      configured.telegram.service.start();
      await committed.promise;
    } finally {
      clearTimeout(timer);
      await configured.telegram.service.stop();
    }
    const { profile } = await profileStore.read();
    assert.equal(profile.state.tx.length, 1);
    assert.equal(profile.state.tx[0].kind, 'e');
    assert.equal(profile.state.tx[0].desc, 'SSD');
    assert.equal(profile.state.tx[0].amount, 250);
    assert.deepEqual(replies.map(reply => reply.chat_id), [1001]);
    assert.match(replies[0].text, /Расход .* записан/);
  } finally {
    await rm(appRoot, { recursive: true, force: true });
  }
});

test('getMe returns only a sanitized bot profile', async () => {
  const api = createTelegramBotApi({
    fetchImpl: async () => response({ ok: true, result: {
      id: 123456789, is_bot: true, first_name: 'Buildbook Helper', username: 'buildbook_helper_bot',
    } }),
  });
  const bot = await api.getMe(token);
  assert.deepEqual(bot, {
    id: '123456789', firstName: 'Buildbook Helper', username: 'buildbook_helper_bot',
    canJoinGroups: false, canReadAllGroupMessages: false, supportsInlineQueries: false,
  });
  assert.equal(JSON.stringify(bot).includes(token), false);
});

test('invalid token errors never include the credential or request URL', async () => {
  const api = createTelegramBotApi({
    fetchImpl: async () => response({ ok: false, error_code: 401, description: 'Unauthorized' }, 401),
  });
  await assert.rejects(api.getMe(token), error => {
    assert.equal(error.code, 'TELEGRAM_TOKEN_REJECTED');
    assert.equal(error.message.includes(token), false);
    return true;
  });
});

test('setMyCommands normalizes valid entries and rejects invalid or duplicate commands', async () => {
  let body;
  const api = createTelegramBotApi({
    fetchImpl: async (_url, options) => {
      body = JSON.parse(options.body);
      return response({ ok: true, result: true });
    },
  });
  await api.setMyCommands(token, [
    { command: '/income', description: 'Добавить доход' },
    { command: 'expense', description: 'Добавить расход' },
  ]);
  assert.deepEqual(body.commands, [
    { command: 'income', description: 'Добавить доход' },
    { command: 'expense', description: 'Добавить расход' },
  ]);
  await assert.rejects(api.setMyCommands(token, [
    { command: 'income', description: 'Первый' },
    { command: 'income', description: 'Повтор' },
  ]), /не должны повторяться/);
});
