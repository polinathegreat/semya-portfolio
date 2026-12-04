-- «Семья»: создание таблиц базы family_db (PostgreSQL)
-- Основа: Script-create.sql из DBeaver, перенесён на модель данных «вариант 3»:
-- справочник roles, роль в group_members, без owner_id в family_groups.
-- Описание таблиц - в документе «Модель данных "Семья" (вариант 3)»

-- таблица users
create table users (
		user_id VARCHAR(20)	PRIMARY KEY,
		is_active BOOLEAN NOT NULL DEFAULT true,
		created_dt TIMESTAMPTZ	NOT NULL DEFAULT now(),
		updated_dt TIMESTAMPTZ);

-- справочник ролей в семейной группе: 1 - владелец, 2 - участник
create table roles (
		id INTEGER PRIMARY KEY,
		name VARCHAR(20) NOT NULL UNIQUE);

-- таблица family_groups (владелец хранится в group_members с ролью «владелец»)
create table family_groups (
		id	INTEGER PRIMARY KEY,
		created_dt TIMESTAMPTZ	NOT NULL DEFAULT now(),
		updated_dt TIMESTAMPTZ);

-- таблица group_members: все члены группы, включая владельца
create table group_members(
		id INTEGER PRIMARY KEY,
		user_id VARCHAR(20) not null references users(user_id),
		entered_dt timestamptz not null default now(),
		updated_dt timestamptz,
		left_dt timestamptz,
		limit_amount numeric not null default 0 check (limit_amount >= 0),
		limit_spent numeric not null default 0 check (limit_spent >= 0),
		group_id integer not null references family_groups(id),
		role_id integer not null references roles(id));

-- клиент одновременно состоит только в одной группе (ни владельцем, ни участником)
create unique index group_members_one_active_group
		on group_members (user_id) where left_dt is null;

-- в группе только один владелец (1 - id роли «владелец»)
create unique index group_members_one_owner
		on group_members (group_id) where role_id = 1;

-- таблица приглашений
create table invitations(
			id INTEGER primary key,
			user_id VARCHAR(20) references users(user_id),
			group_id INTEGER not null references family_groups(id),
			created_dt TIMESTAMPTZ not null default now(),
			updated_dt TIMESTAMPTZ,
			status VARCHAR(20) not null check(status in('ожидает ответа', 'принято', 'отклонено', 'истекло')) default 'ожидает ответа',
			type VARCHAR(30) not null check(type in('по номеру телефона', 'по ссылке')),
			expires_dt TIMESTAMPTZ not null check(expires_dt > created_dt),
			token VARCHAR(64) unique);

-- таблица limit_transactions
create table limit_transactions (
			id INTEGER primary key,
			member_id integer references group_members(id) not null,
			order_id	VARCHAR(20)	NOT NULL unique,
			created_dt 	TIMESTAMPTZ	NOT NULL DEFAULT now(),
			updated_dt 	TIMESTAMPTZ,
			amount	NUMERIC	NOT null CHECK (amount>0),
			status	VARCHAR(30) NOT NULL  DEFAULT 'зарезервировано' CHECK (status IN ('зарезервировано', 'резерв снят', 'списано')),
			refunded_amount	NUMERIC	NOT NULL DEFAULT 0 CHECK (refunded_amount >= 0 AND refunded_amount <= amount));

-- таблица limit_changes
create table limit_changes (
			id INTEGER primary key,
			member_id INTEGER not null references group_members(id),
			changed_by VARCHAR(20) not null references users(user_id),
			old_amount numeric not null check (old_amount>=0),
			new_amount numeric not null check (new_amount>=0),
			changed_dt 	TIMESTAMPTZ	NOT null);
