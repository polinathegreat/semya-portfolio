-- «Семья»: примеры выборок (PostgreSQL)

-- 1. Список текущих участников группы владельца (GET /v1/members).
--    Владельца определяем по токену (X-User-Id), здесь - 'M1A2B3C'.
--    Имена берутся из сервиса данных о пользователях, в family_db их нет.
SELECT m.id AS member_id,
       m.user_id,
       EXISTS (SELECT 1 FROM limit_changes lc WHERE lc.member_id = m.id) AS limit_assigned,
       m.limit_amount
FROM group_members o
JOIN group_members m ON m.group_id = o.group_id
WHERE o.user_id = 'M1A2B3C'
  AND o.role_id = 1
  AND o.left_dt IS NULL
  AND m.role_id = 2
  AND m.left_dt IS NULL
ORDER BY m.entered_dt;

-- 2. Открытие приглашения по ссылке (GET /v1/invitations/{token}):
--    приглашение и владелец группы, чтобы запросить его имя
SELECT i.id, i.status, i.expires_dt, i.group_id,
       o.user_id AS owner_user_id,
       (i.status = 'ожидает ответа' AND i.expires_dt > now()) AS is_valid
FROM invitations i
JOIN group_members o ON o.group_id = i.group_id
                    AND o.role_id = (SELECT id FROM roles WHERE name = 'владелец')
WHERE i.token = 'a8F3kQ9zLm2Xp7Rt';

-- 3. Состоит ли клиент в какой-либо группе - владельцем или участником (409 Conflict)
SELECT gm.group_id, r.name AS role
FROM group_members gm
JOIN roles r ON r.id = gm.role_id
WHERE gm.user_id = 'C7F2A91'
  AND gm.left_dt IS NULL;

-- 4. Остаток лимита каждого действующего участника (не меньше 0, БР-4)
SELECT gm.id AS member_id, gm.user_id, gm.group_id,
       gm.limit_amount, gm.limit_spent,
       GREATEST(gm.limit_amount - gm.limit_spent, 0) AS limit_left
FROM group_members gm
WHERE gm.role_id = 2
  AND gm.left_dt IS NULL
ORDER BY gm.group_id, gm.id;

-- 5. Сколько мест занято в каждой группе: члены группы + действующие приглашения (БР-7, не больше 5)
SELECT g.id AS group_id,
       (SELECT count(*) FROM group_members gm
         WHERE gm.group_id = g.id AND gm.left_dt IS NULL) AS members,
       (SELECT count(*) FROM invitations i
         WHERE i.group_id = g.id AND i.status = 'ожидает ответа' AND i.expires_dt > now()) AS pending_invitations
FROM family_groups g
ORDER BY g.id;

-- 6. История изменений лимита участника
SELECT lc.changed_dt, lc.old_amount, lc.new_amount, lc.changed_by
FROM limit_changes lc
WHERE lc.member_id = 1
ORDER BY lc.changed_dt;

-- 7. Сколько приглашений принято и отклонено по способу отправки
SELECT type,
       count(*) FILTER (WHERE status = 'принято')   AS accepted,
       count(*) FILTER (WHERE status = 'отклонено') AS declined,
       count(*) FILTER (WHERE status = 'истекло')   AS expired
FROM invitations
GROUP BY type;
