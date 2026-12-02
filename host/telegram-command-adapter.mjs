import { DEFAULT_TELEGRAM_COMMAND_SETTINGS } from './telegram-command-settings.mjs';
import { createProfileFinanceAdapter } from './profile-finance-adapter.mjs';
import {
  TELEGRAM_HELP_TEXT,
  buildTelegramFinanceTransactionFromUpdate,
  classifyTelegramCommand,
  parseTelegramFinanceCommand,
} from './telegram-finance-command.mjs';
import { formatTelegramMoney, formatTelegramMonthSummary, telegramMonthKey } from './telegram-month-stats.mjs';

const INCOME_BUTTON = 'Добавить доход';
const EXPENSE_BUTTON = 'Добавить расход';
const STATS_BUTTON = 'Статистика';
const TASKS_BUTTON = 'Задачи на сегодня';
const HELP_BUTTON = 'Справка';
const keyboard = [[INCOME_BUTTON, EXPENSE_BUTTON], [STATS_BUTTON, TASKS_BUTTON], [HELP_BUTTON]];
const CANCEL_BUTTON = 'Отмена';
const OTHER_CATEGORY_BUTTON = 'Другая категория';

function isRecord(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

/**
 * Routes an allowlisted private command to either a canonical finance write
 * or a read-only reply. Read-only commands do not change the profile.
 * The returned reply is sent only after this function resolves, and only to
 * the user already accepted by the allowlist gate.
 */
export function createTelegramCommandAdapter({
  profileStore,
  buildTransaction,
  now = () => new Date(),
  getCommandSettings = async () => DEFAULT_TELEGRAM_COMMAND_SETTINGS,
} = {}) {
  if (!profileStore || typeof profileStore.read !== 'function' || typeof profileStore.write !== 'function') {
    throw new TypeError('A canonical profile store with read/write methods is required.');
  }
  if (typeof now !== 'function') throw new TypeError('A command clock function is required.');
  if (typeof getCommandSettings !== 'function') throw new TypeError('getCommandSettings must be a function.');
  const applyFinance = createProfileFinanceAdapter({
    profileStore,
    buildTransaction: buildTransaction || buildTelegramFinanceTransactionFromUpdate,
  });
  const flows = new Map();
  const categoryKeyboard = categories => {
    const rows = [];
    for (let index = 0; index < categories.length && index < 20; index += 2) {
      rows.push(categories.slice(index, index + 2));
    }
    rows.push([OTHER_CATEGORY_BUTTON, CANCEL_BUTTON]);
    return rows;
  };

  return async function applyTelegramCommand({ update, idempotencyKey } = {}) {
    const settings = await getCommandSettings();
    const text = update?.message?.text;
    const userId = String(update?.message?.from?.id || '');
    const flow = flows.get(userId);
    if (flow && text === CANCEL_BUTTON) {
      flows.delete(userId);
      return { operationId: 'help:' + idempotencyKey, reply: 'Действие отменено.', keyboard };
    }
    if (text === INCOME_BUTTON || text === EXPENSE_BUTTON) {
      const income = text === INCOME_BUTTON;
      const key = income ? 'income' : 'expense';
      if (settings?.[key] !== true) {
        return { operationId: 'disabled:' + key + ':' + idempotencyKey, reply: text + ' — отключено в настройках Buildbook.' };
      }
      flows.set(userId, { kind: income ? 'i' : 'e', step: 'amount' });
      return { operationId: 'help:' + idempotencyKey, reply: 'Введите сумму одним числом, например 1250.', keyboard: [[CANCEL_BUTTON]] };
    }
    if (text === TASKS_BUTTON || text === '/задачи' || text === '/tasks') {
      const current = await profileStore.read();
      const tasks = Array.isArray(current?.profile?.state?.tasks) ? current.profile.state.tasks : [];
      const date = now();
      const today = [date.getFullYear(), String(date.getMonth() + 1).padStart(2, '0'), String(date.getDate()).padStart(2, '0')].join('-');
      const due = tasks.filter(task => task && !task.done && !task.archivedAt && task.due === today);
      const reply = due.length
        ? 'Задачи на сегодня:\n' + due.map((task, index) => (index + 1) + '. ' + String(task.text || 'Без названия') + (task.who ? ' — ' + task.who : '')).join('\n')
        : 'На сегодня открытых задач нет.';
      return { operationId: 'tasks:' + idempotencyKey, reply, keyboard };
    }
    if (flow?.step === 'amount') {
      const input = String(text || '').trim();
      const match = input.match(/^((?:0|[1-9]\d{0,9})(?:[,.]\d{1,2})?)(?:\s+([\s\S]{1,200}))?$/);
      const amount = match?.[1]?.replace(',', '.');
      const inlineCategory = match?.[2]?.trim() || '';
      if (!amount || !/^(?:0|[1-9]\d{0,9})(?:\.\d{1,2})?$/.test(amount) || Number(amount) <= 0 || /[\u0000-\u001f\u007f]/.test(inlineCategory)) {
        return { operationId: 'help:' + idempotencyKey, reply: 'Нужна положительная сумма, например 1250 или 1250,50.', keyboard: [[CANCEL_BUTTON]] };
      }
      if (inlineCategory) {
        flows.set(userId, { ...flow, step: 'description', amount, selectedCategory: inlineCategory });
        return { operationId: 'help:' + idempotencyKey, reply: 'Теперь напишите точное описание: что именно купили или за что получен доход.', keyboard: [[CANCEL_BUTTON]] };
      }
      const current = await profileStore.read();
      const groups = current?.profile?.state?.categories?.[flow.kind] || {};
      const categories = [...new Set(Object.values(groups).flat().filter(item => typeof item === 'string' && item.trim()))];
      flows.set(userId, { ...flow, step: 'category', amount, categories });
      return { operationId: 'help:' + idempotencyKey, reply: 'Выберите категорию или нажмите «Другая категория».', keyboard: categoryKeyboard(categories) };
    }
    if (flow?.step === 'category' || flow?.step === 'custom-category') {
      if (flow.step === 'category' && text === OTHER_CATEGORY_BUTTON) {
        flows.set(userId, { ...flow, step: 'custom-category' });
        return { operationId: 'help:' + idempotencyKey, reply: 'Введите название категории одним сообщением.', keyboard: [[CANCEL_BUTTON]] };
      }
      if (typeof text !== 'string' || !text.trim() || text.length > 200) {
        return { operationId: 'help:' + idempotencyKey, reply: 'Введите название категории от 1 до 200 символов.', keyboard: [[CANCEL_BUTTON]] };
      }
      flows.set(userId, { ...flow, step: 'description', selectedCategory: text.trim() });
      return { operationId: 'help:' + idempotencyKey, reply: 'Теперь напишите точное описание: что именно купили или за что получен доход.', keyboard: [[CANCEL_BUTTON]] };
    }
    if (flow?.step === 'description') {
      if (typeof text !== 'string' || !text.trim() || text.length > 300 || /[\u0000-\u001f\u007f]/.test(text)) {
        return { operationId: 'help:' + idempotencyKey, reply: 'Введите описание от 1 до 300 символов.', keyboard: [[CANCEL_BUTTON]] };
      }
      const description = text.trim();
      const command = (flow.kind === 'i' ? '/доход ' : '/расход ') + flow.amount + ' ' + description;
      const result = await applyFinance({ update: { ...update, message: { ...update.message, text: command }, telegramCategory: flow.selectedCategory }, idempotencyKey });
      flows.delete(userId);
      const label = flow.kind === 'i' ? 'Доход' : 'Расход';
      return { ...result, reply: result?.duplicate ? 'Эта операция уже записана в Buildbook.' : label + ' ' + formatTelegramMoney(Number(flow.amount)) + ' записан в категорию «' + flow.selectedCategory + '»: ' + description, keyboard };
    }
    let command;
    try {
      command = classifyTelegramCommand(text === STATS_BUTTON ? '/stats' : text === HELP_BUTTON ? '/help' : text);
    } catch (error) {
      error.permanent = true;
      if (typeof error.reply !== 'string' || !error.reply.trim()) error.reply = TELEGRAM_HELP_TEXT;
      throw error;
    }
    if (!command) {
      const error = new TypeError('Telegram message is not a command.');
      error.code = 'IGNORED_TELEGRAM_TEXT';
      error.permanent = true;
      // Ordinary chat text is terminally ignored, not a request for help.
      // The inbox processor sends only non-empty explicit replies.
      error.reply = '';
      throw error;
    }
    if (command.type === 'help') {
      if (settings?.help === false) return { operationId: 'disabled:help:' + idempotencyKey, reply: 'Команда помощи отключена в настройках Buildbook.' };
      return { operationId: 'help:' + idempotencyKey, reply: TELEGRAM_HELP_TEXT, keyboard };
    }
    if (command.type === 'stats') {
      if (settings?.stats !== true) return { operationId: 'disabled:stats:' + idempotencyKey, reply: 'Команда статистики отключена в настройках Buildbook.' };
      const current = await profileStore.read();
      if (!current || !isRecord(current.profile)) {
        const error = new Error('Canonical Buildbook profile is not initialized.');
        error.code = 'BUILD_BOOK_PROFILE_UNAVAILABLE';
        throw error;
      }
      const when = now();
      const reply = formatTelegramMonthSummary(current.profile, command.month || telegramMonthKey(when));
      return { operationId: 'stats:' + idempotencyKey, reply };
    }

    let parsed;
    try {
      parsed = parseTelegramFinanceCommand(update?.message?.text);
    } catch (error) {
      error.permanent = true;
      if (typeof error.reply !== 'string' || !error.reply.trim()) error.reply = TELEGRAM_HELP_TEXT;
      throw error;
    }
    if (!parsed) {
      const error = new TypeError('Telegram finance command could not be parsed.');
      error.code = 'INVALID_TELEGRAM_FINANCE_COMMAND';
      error.permanent = true;
      error.reply = TELEGRAM_HELP_TEXT;
      throw error;
    }
    const enabled = parsed.kind === 'i' ? settings?.income === true : settings?.expense === true;
    if (!enabled) {
      const label = parsed.kind === 'i' ? 'доходов' : 'расходов';
      return { operationId: 'disabled:' + (parsed.kind === 'i' ? 'income:' : 'expense:') + idempotencyKey, reply: 'Добавление ' + label + ' отключено в настройках Buildbook.' };
    }
    const result = await applyFinance({ update, idempotencyKey });
    const label = parsed.kind === 'i' ? 'Доход' : 'Расход';
    const reply = result?.duplicate
      ? 'Эта операция уже записана в Buildbook.'
      : label + ' ' + formatTelegramMoney(parsed.amount) + ' записан: ' + parsed.desc;
    return { ...result, reply };
  };
}
