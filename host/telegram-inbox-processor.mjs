/**
 * Processes durable Telegram inbox entries through the canonical domain adapter.
 * The adapter MUST use idempotencyKey as a unique key in the same transaction
 * that commits its domain effect. The inbox alone cannot make external writes
 * exactly-once.
 */
function validateInboxCommand(item) {
  const update = item?.update;
  const message = update?.message;
  const userId = String(item?.userId ?? '');
  const botId = String(item?.botId ?? '');
  const key = String(item?.key ?? '');
  if (!/^\d{1,16}$/.test(userId)
    || !Number.isSafeInteger(Number(userId)) || Number(userId) <= 0
    || String(Number(userId)) !== userId
    || !/^\d{1,16}$/.test(botId)
    || Number(botId) <= 0 || !Number.isSafeInteger(Number(botId))
    || String(Number(botId)) !== botId
    || !/^\d{1,16}:\d+$/.test(key)
    || key !== botId + ':' + String(item?.updateId)
    || !Number.isSafeInteger(item?.updateId) || item.updateId < 0 || item.updateId >= Number.MAX_SAFE_INTEGER
    || update?.update_id !== item.updateId
    || !message
    || !Number.isSafeInteger(message.message_id)
    || message.message_id < 0
    || String(message.from?.id ?? '') !== userId
    || String(message.chat?.id ?? '') !== userId
    || message.chat?.type !== 'private'
    || typeof message.text !== 'string'
    || message.text.length === 0
    || message.text.length > 4096) {
    const error = new TypeError('Telegram inbox item failed the private-text command validation.');
    error.code = 'INVALID_TELEGRAM_INBOX_ITEM';
    throw error;
  }

  // Treat the durable file as untrusted too. Rebuild the narrow envelope
  // instead of forwarding arbitrary extra fields from a tampered record.
  return {
    update_id: item.updateId,
    message: {
      message_id: message.message_id,
      from: { id: Number(userId) },
      chat: { id: Number(userId), type: 'private' },
      text: message.text,
    },
  };
}

export function createTelegramInboxProcessor({ inbox, applyUpdate, deliverReply, onEvent = () => {} } = {}) {
  if (!inbox || typeof inbox.nextPending !== 'function'
    || typeof inbox.markProcessing !== 'function'
    || typeof inbox.markPending !== 'function'
    || typeof inbox.markCompleted !== 'function'
    || typeof inbox.markRejected !== 'function') {
    throw new TypeError('A compatible durable Telegram inbox is required.');
  }
  if (typeof applyUpdate !== 'function') throw new TypeError('A canonical domain update adapter is required.');
  if (typeof onEvent !== 'function') throw new TypeError('onEvent must be a function.');
  if (deliverReply !== undefined && typeof deliverReply !== 'function') {
    throw new TypeError('deliverReply must be a function when supplied.');
  }
  if (typeof deliverReply === 'function' && typeof inbox.markReplyDelivered !== 'function') {
    throw new TypeError('A durable inbox reply-delivery transition is required when Telegram replies are enabled.');
  }

  let active = false;
  async function emit(event) { try { await onEvent(event); } catch {} }

  function requireTransition(result, transition) {
    if (result === false) {
      const error = new Error(`Telegram inbox item could not be moved to ${transition}.`);
      error.code = 'TELEGRAM_INBOX_TRANSITION_FAILED';
      throw error;
    }
  }

  async function sendReply(item, text, keyboard) {
    if (!text || typeof deliverReply !== 'function') return false;
    if (typeof text !== 'string' || !text.trim() || text.length > 3500) {
      const error = new Error('Telegram reply was rejected before sending.');
      error.code = 'INVALID_TELEGRAM_REPLY';
      throw error;
    }
    await deliverReply({
      chatId: item.userId,
      text,
      replyToMessageId: item.validatedUpdate?.message?.message_id,
      ...(keyboard ? { keyboard } : {}),
    });
    return true;
  }

  async function deliverReplyOnce(item, text, keyboard) {
    if (item.replyDeliveredAt) return;
    if (await sendReply(item, text, keyboard)) {
      requireTransition(await inbox.markReplyDelivered(item.id), 'reply-delivered');
      item.replyDeliveredAt = new Date().toISOString();
    }
  }

  async function processOne() {
    if (active) throw new Error('Telegram inbox processing is already in progress.');
    active = true;
    try {
      const item = await inbox.nextPending();
      if (!item) return { processed: false, reason: 'empty' };
      if (!await inbox.markProcessing(item.id)) return { processed: false, reason: 'claimed_elsewhere' };

      let permanentFailureHandled = false;
      try {
        try {
          item.validatedUpdate = validateInboxCommand(item);
        } catch (error) {
          requireTransition(await inbox.markRejected(item.id, error?.message || 'Invalid inbox item'), 'rejected');
          await emit({ action: 'telegram_inbox_rejected', status: 'error', message: 'Запись входящего сообщения отклонена: нарушена проверка целостности.', telegramUserId: item.userId, updateId: item.updateId });
          // The malformed record is now terminal and its payload has been
          // purged. Treat it as consumed work so one corrupt item cannot stall
          // the remaining durable queue or prevent the next poll cycle.
          return { processed: true, rejected: true, itemId: item.id, reason: 'invalid_inbox_item' };
        }
        const result = await applyUpdate({
          update: structuredClone(item.validatedUpdate),
          userId: item.userId,
          idempotencyKey: item.key,
          inboxItemId: item.id,
        });
        const operationId = result?.operationId ?? result?.id;
        const normalizedOperationId = typeof operationId === 'string'
          ? operationId.trim()
          : Number.isSafeInteger(operationId) && operationId >= 0
            ? String(operationId)
            : '';
        if (!normalizedOperationId || normalizedOperationId.length > 256) {
          const error = new Error('Canonical adapter did not return a valid committed Buildbook operation ID.');
          error.code = 'MISSING_CANONICAL_OPERATION_ID';
          throw error;
        }
        // Persist successful delivery before completion so retries after a later
        // local failure do not intentionally send the same reply again. A crash
        // between Telegram accepting the message and this durable transition is
        // still ambiguous; Telegram does not provide an idempotency key for sends.
        await deliverReplyOnce(item, typeof result?.reply === 'string' ? result.reply : '', result?.keyboard);
        const completed = await inbox.markCompleted(item.id, normalizedOperationId);
        if (completed === false) {
          throw new Error('Telegram inbox item could not be marked completed; retry requires an idempotent domain adapter.');
        }
        const disabled = normalizedOperationId.startsWith('disabled:');
        const readOnly = normalizedOperationId.startsWith('stats:') || normalizedOperationId.startsWith('help:');
        await emit({
          action: disabled ? 'telegram_command_disabled' : readOnly ? 'telegram_command_processed' : 'telegram_operation_committed',
          status: disabled ? 'error' : 'success',
          message: disabled ? 'Команда отключена настройками; финансовые данные не изменены.' : readOnly ? 'Команда выполнена без изменения финансовых данных.' : 'Финансовая операция успешно сохранена в Buildbook.',
          telegramUserId: item.userId,
          updateId: item.updateId,
          operationId: normalizedOperationId,
        });
        return { processed: true, itemId: item.id, operationId: normalizedOperationId };
      } catch (error) {
        if (!permanentFailureHandled && error?.code !== 'INVALID_TELEGRAM_INBOX_ITEM') {
          if (error?.permanent === true) {
            if (typeof error.reply === 'string' && error.reply.trim()) {
              try {
                await deliverReplyOnce(item, error.reply);
              } catch (replyError) {
                permanentFailureHandled = true;
                requireTransition(await inbox.markPending(item.id, 'Canonical adapter failed; retry scheduled.'), 'pending');
                throw replyError;
              }
            }
            // Unsupported or malformed user commands are terminal; retrying them
            // forever would block every later item in the ordered inbox.
            requireTransition(await inbox.markRejected(item.id, 'Telegram command is unsupported or invalid.'), 'rejected');
            await emit({ action: 'telegram_command_rejected', status: 'error', message: 'Команда отклонена: неизвестная команда или неверный формат.', telegramUserId: item.userId, updateId: item.updateId });
            permanentFailureHandled = true;
            // A user-level terminal rejection is not a service failure. Report
            // it as consumed work so the runtime can continue draining the inbox.
            return { processed: true, rejected: true, itemId: item.id };
          } else {
            const safeMessage = 'Canonical adapter failed; retry scheduled.';
            // Do not persist arbitrary exception text: adapters may include user data,
            // request bodies, filesystem paths, or credentials in error messages.
            requireTransition(await inbox.markPending(item.id, safeMessage), 'pending');
            await emit({ action: 'telegram_processing_error', status: 'error', message: 'Ошибка обработки сообщения; задача возвращена в очередь.', telegramUserId: item.userId, updateId: item.updateId });
          }
        }
        throw error;
      }
    } finally {
      active = false;
    }
  }

  return Object.freeze({ processOne });
}
