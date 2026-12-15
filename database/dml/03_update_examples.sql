-- «Семья»: примеры изменения данных (PostgreSQL)
-- Выполнять после 01_create_tables.sql и 02_insert_examples.sql

-- 0. Подготовка примера: новый клиент, который ещё не состоит в группе,
--    и владелец группы 6 создаёт для него ссылку-приглашение (срок 72 часа, БР-6)
INSERT INTO users (user_id) VALUES ('F4R7T2Y');

INSERT INTO invitations (id, user_id, group_id, status, type, expires_dt, token)
VALUES (21, NULL, 6, 'ожидает ответа', 'по ссылке', now() + interval '72 hours', 'Hx7Pq2Lm9Tz4Kd1W');

-- 1. Принятие приглашения по ссылке (POST /v1/members) - одной транзакцией:
--    добавить участника, сменить статус приглашения, записать user_id клиента.
--    Даже при одновременных запросах в группе не больше 5 человек (БР-7),
--    а одно приглашение принимается только один раз.
BEGIN;

-- 1.1. Блокируем строку группы из приглашения: другие принятия в эту группу
--      ждут, пока транзакция не завершится, и считают участников уже после неё
SELECT g.id
FROM family_groups g
JOIN invitations i ON i.group_id = g.id
WHERE i.token = 'Hx7Pq2Lm9Tz4Kd1W'
FOR UPDATE OF g;

-- 1.2. Отмечаем приглашение принятым. Второй одновременный запрос с тем же
--      кодом увидит статус «принято» и не изменит ни одной строки (410 Gone)
UPDATE invitations
SET status = 'принято',
    user_id = 'F4R7T2Y',
    updated_dt = now()
WHERE token = 'Hx7Pq2Lm9Tz4Kd1W'
  AND status = 'ожидает ответа'
  AND expires_dt > now();

-- 1.3. Добавляем участника, только если в группе меньше 5 действующих членов,
--      включая владельца (БР-7). Если строка не добавилась - ROLLBACK и 409 GROUP_FULL
INSERT INTO group_members (id, user_id, group_id, role_id)
SELECT 22, 'F4R7T2Y', i.group_id, 2
FROM invitations i
WHERE i.token = 'Hx7Pq2Lm9Tz4Kd1W'
  AND i.status = 'принято'
  AND i.user_id = 'F4R7T2Y'
  AND (SELECT count(*) FROM group_members gm
        WHERE gm.group_id = i.group_id
          AND gm.left_dt IS NULL) < 5;

COMMIT;

-- 2. Владелец назначает лимит новому участнику: новое значение и запись в историю
BEGIN;

INSERT INTO limit_changes (id, member_id, changed_by, old_amount, new_amount, changed_dt)
SELECT 17, gm.id, 'W5E1R9T', gm.limit_amount, 3000, now()
FROM group_members gm
WHERE gm.id = 22;

UPDATE group_members
SET limit_amount = 3000,
    updated_dt = now()
WHERE id = 22;

COMMIT;

-- 3. Участник оформляет заказ: резерв суммы, только если она не больше остатка лимита (БР-2)
BEGIN;

UPDATE group_members
SET limit_spent = limit_spent + 1200,
    updated_dt = now()
WHERE id = 22
  AND left_dt IS NULL
  AND limit_amount - limit_spent >= 1200;

INSERT INTO limit_transactions (id, member_id, order_id, amount, status)
VALUES (18, 22, 'ORD-100018', 1200, 'зарезервировано');

COMMIT;

-- 4. Оплата способом владельца прошла: резерв списывается
UPDATE limit_transactions
SET status = 'списано',
    updated_dt = now()
WHERE order_id = 'ORD-100018'
  AND status = 'зарезервировано';

-- 5. Частичный возврат товара на 200 ₽: сумма возвращается в остаток лимита (БР-5)
BEGIN;

UPDATE limit_transactions
SET refunded_amount = refunded_amount + 200,
    updated_dt = now()
WHERE order_id = 'ORD-100018';

UPDATE group_members
SET limit_spent = limit_spent - 200,
    updated_dt = now()
WHERE id = 22
  AND left_dt IS NULL;

COMMIT;

-- 6. Владелец исключает участника: строка не удаляется, заполняется left_dt
UPDATE group_members
SET left_dt = now(),
    updated_dt = now()
WHERE id = 11
  AND role_id = 2
  AND left_dt IS NULL;

-- 7. Фоновая задача: непринятые приглашения старше 72 часов переводятся в «истекло»
UPDATE invitations
SET status = 'истекло',
    updated_dt = now()
WHERE status = 'ожидает ответа'
  AND expires_dt <= now();
