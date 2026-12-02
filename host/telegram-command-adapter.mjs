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
const HELP_BUTTON = 'Справка';
const keyboard = [[INCOME_BUTTON, EXPENSE_BUTTON], [STATS_BUTTON, HELP_BUTTON]];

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

  return async function applyTelegramCommand({ update, idempotencyKey } = {}) {
    const settings = await getCommandSettings();
    const text = update?.message?.text;
    if (text === INCOME_BUTTON || text === EXPENSE_BUTTON) {
      const income = text === INCOME_BUTTON;
      const key = income ? 'income' : 'expense';
      if (settings?.[key] !== true) {
        return { operationId: 'disabled:' + key + ':' + idempotencyKey, reply: text + ' — отключено в настройках Buildbook.' };
      }
      const example = income ? '/доход 1250 Продажа' : '/расход 450 Закупка';
      return { operationId: 'help:' + idempotencyKey, reply: 'Отправьте сумму и описание в таком формате:\n' + example };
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
